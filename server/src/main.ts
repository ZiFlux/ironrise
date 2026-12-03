import 'reflect-metadata';
import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';

// Типов express в зависимостях нет — описываем только нужное.
type Parser = (req: unknown, res: unknown, next: () => void) => void;
// eslint-disable-next-line @typescript-eslint/no-require-imports
const express = require('express') as {
  json(o: { limit: string }): Parser;
  urlencoded(o: { extended: boolean; limit: string }): Parser;
};

async function bootstrap() {
  // .env для разработки; в продакшене переменные приходят из окружения.
  try {
    process.loadEnvFile();
  } catch {
    // файла нет — используем окружение как есть
  }
  // Свои парсеры тела: обычный предел 100 КБ, а копии прогресса тренировок (п. 153) —
  // до 1 МБ (журнал на 500 тренировок). Порядок важен: первый разобравший тело — главный.
  const app = await NestFactory.create(AppModule, { bodyParser: false });
  app.use('/v1/me/training-state', express.json({ limit: '1mb' }));
  app.use(express.json({ limit: '100kb' }));
  app.use(express.urlencoded({ extended: true, limit: '100kb' }));
  app.setGlobalPrefix('v1', { exclude: ['health', 'privacy', 'admin'] });
  const port = Number(process.env.PORT ?? 3000);
  await app.listen(port);
  console.log(`IronRise API listening on http://localhost:${port}`);
}

void bootstrap();
