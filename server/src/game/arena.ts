/**
 * Арена (docs/DUELS_2.md, А): рейтинг бойца по Эло. Соперники — слепки живых
 * игроков (их ведёт ИИ). Ожидаемый исход — наполовину по рейтингу, наполовину по
 * шансу победы на старте боя (учитывает силу): победа над сильным ценится выше,
 * «фарм» слабых почти ничего не даёт.
 */

export const ARENA_START_RATING = 1000;
export const ARENA_MIN_RATING = 100;
/** Рейтинговых боёв в день: защита от накрутки и выгорания. */
export const ARENA_FIGHTS_PER_DAY = 5;
/** Соперник — в этом окне рейтинга (сначала узком, если мало — шире). */
export const ARENA_WINDOWS = [150, 300, 600] as const;
/** Дальше этого окна бой не рейтинговый — сервер его не начнёт. */
export const ARENA_MAX_GAP = 600;
/** Первые бои двигают рейтинг сильнее — быстрее находишь свой уровень. */
export const ARENA_K_NEW = 48;
export const ARENA_K = 32;
export const ARENA_NEW_FIGHTS = 10;

export const ARENA_DIVISIONS = [
  { id: 'rookie', title: 'Новичок', from: 0 },
  { id: 'fighter', title: 'Боец', from: 1100 },
  { id: 'veteran', title: 'Ветеран', from: 1250 },
  { id: 'champion', title: 'Чемпион', from: 1400 },
  { id: 'legend', title: 'Легенда', from: 1600 },
] as const;

export const arenaDivision = (rating: number) =>
  [...ARENA_DIVISIONS].reverse().find((d) => rating >= d.from) ?? ARENA_DIVISIONS[0];

/** Ожидаемый исход атакующего по рейтингам (классический Эло). */
export const eloExpected = (ratingA: number, ratingD: number): number => 1 / (1 + 10 ** ((ratingD - ratingA) / 400));

/**
 * Изменение рейтинга после боя. [startChance] — шанс победы атакующего на старте
 * боя (combat.ts winChance): сила учтена. Защищающийся (его вёл ИИ) получает
 * половину встречного изменения — меньше риска, пока ты не в сети.
 */
export const arenaDeltas = (args: {
  ratingA: number;
  ratingD: number;
  fightsA: number;
  startChance: number;
  won: boolean;
}): { attacker: number; defender: number } => {
  const expected = 0.5 * eloExpected(args.ratingA, args.ratingD) + 0.5 * args.startChance;
  const k = args.fightsA < ARENA_NEW_FIGHTS ? ARENA_K_NEW : ARENA_K;
  const attacker = Math.round(k * ((args.won ? 1 : 0) - expected));
  return { attacker, defender: -Math.round(attacker / 2) };
};

export const clampRating = (r: number) => Math.max(ARENA_MIN_RATING, Math.round(r));
