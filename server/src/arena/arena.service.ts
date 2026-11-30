import { BadRequestException, ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { localDay } from '../common/day';
import { capDuelCoins, duelCoinsToday } from '../economy/duel-coins';
import {
  ARENA_FIGHTS_PER_DAY,
  ARENA_MAX_GAP,
  ARENA_WINDOWS,
  arenaDeltas,
  arenaDivision,
  clampRating,
} from '../game/arena';
import { startCombat, winChance } from '../game/combat';
import { GameConfig as C } from '../game/config';
import { FighterSnapshot } from '../game/duel';
import { SEASON_POINTS } from '../game/season';
import { Prisma } from '../generated/prisma/client';
import { HeroService } from '../hero/hero.service';
import { PrismaService } from '../prisma.service';
import { PushService } from '../push/push.service';
import { auraSnapshot } from '../season/aura-service';
import { addSeasonPoints } from '../season/season';
import { snapshotOf } from '../social/social.service';

type Tx = Prisma.TransactionClient;

/** Сколько соперников предлагать и из скольких выбирать по силе. */
const OFFER = 3;
const POOL = 12;
/** Соперник по силе — в пределах этой доли от твоей (если таких мало — ближайшие). */
const POWER_GAP = 0.25;

/**
 * Арена (docs/DUELS_2.md, А): рейтинговые бои со слепками живых игроков.
 * Рейтинг и награды считает сервер; бой идёт через FightsService (opponentKind 'arena').
 */
@Injectable()
export class ArenaService {
  constructor(
    private readonly db: PrismaService,
    private readonly hero: HeroService,
    private readonly push: PushService,
  ) {}

  private async me(userId: string, db: Tx | PrismaService = this.db) {
    const p = await db.profile.findUniqueOrThrow({
      where: { userId },
      select: { arenaRating: true, arenaFights: true, timezone: true },
    });
    const day = localDay(new Date(), p.timezone);
    const today = await db.duel.findMany({
      where: { attackerId: userId, opponentKind: 'arena', day },
      select: { opponentId: true },
    });
    return { ...p, day, foughtToday: new Set(today.map((d) => d.opponentId)), fightsToday: today.length };
  }

  /** Экран арены: рейтинг, дивизион, бои на сегодня, место и соперники. */
  async overview(userId: string) {
    const me = await this.me(userId);
    const place = (await this.db.profile.count({ where: { arenaFights: { gt: 0 }, arenaRating: { gt: me.arenaRating } } })) + 1;
    return {
      rating: me.arenaRating,
      division: arenaDivision(me.arenaRating),
      fights: me.arenaFights,
      fightsToday: me.fightsToday,
      fightsPerDay: ARENA_FIGHTS_PER_DAY,
      place: me.arenaFights > 0 ? place : null,
      opponents: me.fightsToday >= ARENA_FIGHTS_PER_DAY ? [] : await this.opponents(userId, me),
    };
  }

  /** Соперники: живые игроки близко по рейтингу и силе, с кем сегодня ещё не бился. */
  private async opponents(userId: string, me: Awaited<ReturnType<ArenaService['me']>>) {
    const myPower = (await this.hero.state(userId)).power;
    let pool: { userId: string; arenaRating: number }[] = [];
    for (const w of ARENA_WINDOWS) {
      pool = await this.db.profile.findMany({
        where: {
          userId: { not: userId, notIn: [...me.foughtToday] },
          arenaRating: { gte: me.arenaRating - w, lte: me.arenaRating + w },
          lastActiveDay: { not: null },
          user: { bannedAt: null },
        },
        select: { userId: true, arenaRating: true },
        orderBy: { updatedAt: 'desc' },
        take: POOL,
      });
      if (pool.length >= OFFER) break;
    }
    const states = await Promise.all(pool.map(async (p) => ({ p, h: await this.hero.state(p.userId) })));
    const near = states.filter(({ h }) => Math.abs(h.power - myPower) <= myPower * POWER_GAP);
    const pick = (near.length >= OFFER ? near : states)
      .sort((x, y) => Math.abs(x.h.power - myPower) - Math.abs(y.h.power - myPower))
      .slice(0, OFFER);
    return pick.map(({ p, h }) => ({
      ...snapshotOf(p.userId, h),
      rating: p.arenaRating,
      division: arenaDivision(p.arenaRating),
    }));
  }

  /** Перед боем: соперник живой, в окне рейтинга, лимиты дня. */
  async prepare(tx: Tx, userId: string, opponentId: string) {
    if (opponentId === userId) throw new BadRequestException('Cannot fight yourself');
    const me = await this.me(userId, tx);
    if (me.fightsToday >= ARENA_FIGHTS_PER_DAY) throw new ConflictException('Daily arena limit reached');
    if (me.foughtToday.has(opponentId)) throw new ConflictException('Already fought this player today');
    const opp = await tx.profile.findUnique({
      where: { userId: opponentId },
      select: { arenaRating: true, lastActiveDay: true, user: { select: { bannedAt: true } } },
    });
    if (!opp || opp.user.bannedAt || opp.lastActiveDay === null) throw new NotFoundException('No such player');
    if (Math.abs(opp.arenaRating - me.arenaRating) > ARENA_MAX_GAP) throw new ConflictException('Rating gap too large');
    const attacker = { ...snapshotOf(userId, await this.hero.state(userId, tx)), aura: await auraSnapshot(tx, userId) };
    const defender = { ...snapshotOf(opponentId, await this.hero.state(opponentId, tx)), aura: await auraSnapshot(tx, opponentId) };
    return { day: me.day, attacker: attacker as FighterSnapshot, defender: defender as FighterSnapshot };
  }

  /** Итог: рейтинг обоим (защищающемуся — половина), монеты, очки сезона, пуш сопернику. */
  async settle(
    tx: Tx,
    userId: string,
    args: { opponentId: string; won: boolean; duelId: string; seed: number; a: FighterSnapshot; d: FighterSnapshot },
  ) {
    await tx.$executeRaw`SELECT 1 FROM "Profile" WHERE "userId" = ${args.opponentId}::uuid FOR UPDATE`;
    const me = await tx.profile.findUniqueOrThrow({ where: { userId }, select: { arenaRating: true, arenaFights: true } });
    const opp = await tx.profile.findUniqueOrThrow({ where: { userId: args.opponentId }, select: { arenaRating: true } });
    const startChance = winChance(startCombat(args.a, args.d, args.seed), args.a, args.d);
    const delta = arenaDeltas({
      ratingA: me.arenaRating,
      ratingD: opp.arenaRating,
      fightsA: me.arenaFights,
      startChance,
      won: args.won,
    });
    const ratingA = clampRating(me.arenaRating + delta.attacker);
    const ratingD = clampRating(opp.arenaRating + delta.defender);
    await tx.profile.update({ where: { userId }, data: { arenaRating: ratingA, arenaFights: { increment: 1 } } });
    await tx.profile.update({ where: { userId: args.opponentId }, data: { arenaRating: ratingD } });

    const coins = capDuelCoins(args.won ? C.duelWinCoins : C.duelLossCoins, await duelCoinsToday(tx, userId));
    if (coins > 0) await tx.walletTx.create({ data: { userId, amount: coins, reason: 'duel', refId: args.duelId } });
    await addSeasonPoints(tx, userId, args.won ? SEASON_POINTS.duelWin : SEASON_POINTS.duelLoss);

    const change = ratingD - opp.arenaRating;
    this.push.notify(args.opponentId, {
      type: 'attacked',
      title: args.won ? 'Тебя победили на арене' : 'Ты отбился на арене!',
      body: `${args.a.name} вызвал тебя на арене. Рейтинг ${change >= 0 ? '+' : ''}${change}. Ответь реваншем`,
      screen: 'duels',
    });
    return {
      coins,
      arena: {
        rating: ratingA,
        change: ratingA - me.arenaRating,
        division: arenaDivision(ratingA),
        startChance,
      },
    };
  }

  /** Топ арены: 50 лучших и твоё место. */
  async top(userId: string) {
    const rows = await this.db.profile.findMany({
      where: { arenaFights: { gt: 0 }, user: { bannedAt: null } },
      orderBy: [{ arenaRating: 'desc' }, { arenaFights: 'desc' }],
      take: 50,
      select: { userId: true, nickname: true, arenaRating: true },
    });
    const me = await this.me(userId);
    return {
      entries: rows.map((r, i) => ({
        place: i + 1,
        name: r.nickname,
        rating: r.arenaRating,
        division: arenaDivision(r.arenaRating).title,
        isPlayer: r.userId === userId,
      })),
      me: { rating: me.arenaRating, division: arenaDivision(me.arenaRating).title, fights: me.arenaFights },
    };
  }
}
