import { TrainingStateSchema, sanitizeTrainingState } from '../src/training-state/training-state-schema';

describe('копия прогресса тренировок (п. 153)', () => {
  it('принимает известные разделы и отвергает лишние', () => {
    expect(TrainingStateSchema.safeParse({ version: 1, data: { program: { level: 3 }, records: {} } }).success).toBe(true);
    expect(TrainingStateSchema.safeParse({ version: 1, data: { xp: 1_000_000 } }).success).toBe(false);
    expect(TrainingStateSchema.safeParse({ version: 0, data: {} }).success).toBe(false);
    expect(TrainingStateSchema.safeParse({ data: {} }).success).toBe(false);
  });

  it('без согласия на пульс убирает пульс покоя и пульс тренировок', () => {
    const out = sanitizeTrainingState(
      { body: { age: 30, restingHeartRate: 60 }, log: [{ at: 'x', avgHr: 120, maxHr: 160, xp: 5 }] },
      { health: false, wellbeing: true },
    );
    expect(out.body).toEqual({ age: 30 });
    expect(out.log).toEqual([{ at: 'x', xp: 5 }]);
  });

  it('без согласия на самочувствие убирает жалобы на боль', () => {
    const out = sanitizeTrainingState(
      { program: { level: 2, painReports: [{ zone: 'knee' }] } },
      { health: true, wellbeing: false },
    );
    expect(out.program).toEqual({ level: 2 });
  });

  it('с согласиями ничего не трогает', () => {
    const data = { body: { restingHeartRate: 60 }, program: { painReports: [] }, log: [{ avgHr: 1 }] };
    expect(sanitizeTrainingState(data, { health: true, wellbeing: true })).toEqual(data);
  });
});
