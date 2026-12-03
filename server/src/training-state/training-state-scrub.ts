/** Согласие отозвано — вычистить данные о здоровье и из копии прогресса (п. 153). */
import { Prisma } from '../generated/prisma/client';
import type { PrismaService } from '../prisma.service';
import { sanitizeTrainingState } from './training-state-schema';

export async function scrubTrainingState(db: Pick<PrismaService, 'trainingState' | 'profile'>, userId: string) {
  const row = await db.trainingState.findUnique({ where: { userId } });
  if (!row || typeof row.data !== 'object' || row.data === null || Array.isArray(row.data)) return;
  const p = await db.profile.findUnique({
    where: { userId },
    select: { healthConsentAt: true, wellbeingConsentAt: true },
  });
  const data = sanitizeTrainingState(row.data as Record<string, unknown>, {
    health: p?.healthConsentAt != null,
    wellbeing: p?.wellbeingConsentAt != null,
  });
  const json = JSON.stringify(data);
  await db.trainingState.update({
    where: { userId },
    data: { data: data as Prisma.InputJsonValue, bytes: Buffer.byteLength(json) },
  });
}
