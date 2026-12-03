/**
 * Копия прогресса тренировок с телефона (п. 153): проверка и вычистка — без Nest,
 * чтобы тестировать отдельно. Сервер содержимое не толкует: это восстановление
 * после выхода, сброса данных или на новом телефоне. Опыт, монеты и сила отсюда
 * не берутся — их сервер считает по тренировкам, поэтому подделка копии ничего не даёт.
 */
import { z } from 'zod';

/** Разделы копии: что лежит на телефоне под своими ключами. */
export const TRAINING_STATE_SECTIONS = [
  'body',
  'program',
  'records',
  'entryTests',
  'gymTests',
  'log',
  'favorites',
  'rest',
  'circuitRest',
  'healthRisk',
] as const;

/** Потолок копии: журнал на 500 тренировок с подходами — около 400 КБ. */
export const TRAINING_STATE_MAX_BYTES = 900_000;

/** Не чаще стольких сохранений за 10 минут на аккаунт: телефон шлёт после изменений. */
export const TRAINING_STATE_PUTS_PER_10_MIN = 20;

const section = z.unknown().optional();

export const TrainingStateSchema = z.object({
  /** Версия формата копии на телефоне. */
  version: z.number().int().min(1).max(1000),
  data: z.strictObject(Object.fromEntries(TRAINING_STATE_SECTIONS.map((k) => [k, section])) as Record<
    (typeof TRAINING_STATE_SECTIONS)[number],
    typeof section
  >),
});

export type TrainingStateInput = z.infer<typeof TrainingStateSchema>;

const isObject = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v);

/**
 * Убрать данные о здоровье, на которые нет согласия (152-ФЗ, ст. 10): без согласия
 * на пульс — пульс покоя и пульс тренировок в журнале, без согласия на самочувствие —
 * жалобы на боль в программе. Телефон делает то же сам; здесь — страховка.
 */
export function sanitizeTrainingState(
  data: Record<string, unknown>,
  consent: { health: boolean; wellbeing: boolean },
): Record<string, unknown> {
  const out: Record<string, unknown> = { ...data };
  if (!consent.health) {
    if (isObject(out.body)) {
      const { restingHeartRate: _, ...body } = out.body;
      out.body = body;
    }
    if (Array.isArray(out.log)) {
      out.log = out.log.map((w) => {
        if (!isObject(w)) return w;
        const { avgHr: _a, maxHr: _m, ...rest } = w;
        return rest;
      });
    }
  }
  if (!consent.wellbeing && isObject(out.program)) {
    const { painReports: _, ...program } = out.program;
    out.program = program;
  }
  return out;
}
