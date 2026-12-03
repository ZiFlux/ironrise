/**
 * Копия прогресса тренировок (п. 153): телефон сохраняет её после изменений и
 * забирает при входе — выход, сброс данных и новый телефон не обнуляют программу,
 * рабочие веса и рекорды. Только свои данные (userId из токена), лимит размера и частоты.
 */
import { Body, Controller, Get, HttpCode, HttpException, Put, UseGuards } from '@nestjs/common';
import { AuthGuard, UserId } from '../auth/auth.guard';
import { RateLimiter } from '../common/rate-limit';
import { ZodPipe } from '../common/zod';
import { Prisma } from '../generated/prisma/client';
import { PrismaService } from '../prisma.service';
import {
  TRAINING_STATE_MAX_BYTES,
  TRAINING_STATE_PUTS_PER_10_MIN,
  TrainingStateSchema,
  type TrainingStateInput,
  sanitizeTrainingState,
} from './training-state-schema';

const putsByUser = new RateLimiter(TRAINING_STATE_PUTS_PER_10_MIN, 10 * 60_000);

@Controller()
@UseGuards(AuthGuard)
export class TrainingStateController {
  constructor(private readonly db: PrismaService) {}

  /** Копия и время сохранения; копии ещё нет — {data: null}. */
  @Get('me/training-state')
  async get(@UserId() userId: string) {
    const row = await this.db.trainingState.findUnique({ where: { userId } });
    return row ? { data: row.data, updatedAt: row.updatedAt.toISOString() } : { data: null, updatedAt: null };
  }

  @Put('me/training-state')
  @HttpCode(200)
  async put(@UserId() userId: string, @Body(new ZodPipe(TrainingStateSchema)) body: TrainingStateInput) {
    if (!putsByUser.allow(userId)) throw new HttpException('Too many saves', 429);
    const profile = await this.db.profile.findUniqueOrThrow({
      where: { userId },
      select: { healthConsentAt: true, wellbeingConsentAt: true },
    });
    const data = sanitizeTrainingState(
      { version: body.version, ...body.data },
      { health: profile.healthConsentAt !== null, wellbeing: profile.wellbeingConsentAt !== null },
    );
    const json = JSON.stringify(data);
    const bytes = Buffer.byteLength(json);
    if (bytes > TRAINING_STATE_MAX_BYTES) throw new HttpException('Training state is too large', 413);
    const value = data as Prisma.InputJsonValue;
    const row = await this.db.trainingState.upsert({
      where: { userId },
      create: { userId, data: value, bytes },
      update: { data: value, bytes },
      select: { updatedAt: true },
    });
    return { updatedAt: row.updatedAt.toISOString() };
  }
}
