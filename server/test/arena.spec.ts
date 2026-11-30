import { ARENA_K_NEW, arenaDeltas, arenaDivision, clampRating, eloExpected } from '../src/game/arena';

describe('арена: рейтинг бойца', () => {
  it('равные по рейтингу и шансу: победа +K/2, поражение −K/2; защищающемуся — половина', () => {
    const win = arenaDeltas({ ratingA: 1000, ratingD: 1000, fightsA: 0, startChance: 0.5, won: true });
    const loss = arenaDeltas({ ratingA: 1000, ratingD: 1000, fightsA: 0, startChance: 0.5, won: false });
    expect(win.attacker).toBe(ARENA_K_NEW / 2);
    expect(loss.attacker).toBe(-ARENA_K_NEW / 2);
    expect(win.defender).toBe(-ARENA_K_NEW / 4);
  });

  it('победа над сильным ценится выше, «фарм» слабого — почти ничего', () => {
    const underdog = arenaDeltas({ ratingA: 1000, ratingD: 1000, fightsA: 20, startChance: 0.15, won: true });
    const farm = arenaDeltas({ ratingA: 1000, ratingD: 1000, fightsA: 20, startChance: 0.95, won: true });
    expect(underdog.attacker).toBeGreaterThan(20);
    expect(farm.attacker).toBeLessThan(underdog.attacker / 2);
    // Проиграть заведомо сильному почти не больно.
    expect(arenaDeltas({ ratingA: 1000, ratingD: 1000, fightsA: 20, startChance: 0.05, won: false }).attacker).toBeGreaterThan(-18);
  });

  it('Эло и дивизионы', () => {
    expect(eloExpected(1200, 1000)).toBeGreaterThan(0.7);
    expect(arenaDivision(1000).title).toBe('Новичок');
    expect(arenaDivision(1100).title).toBe('Боец');
    expect(arenaDivision(1650).title).toBe('Легенда');
    expect(clampRating(40)).toBe(100);
  });
});
