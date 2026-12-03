-- Копия прогресса тренировок с телефона (п. 153): программа, рабочие веса, рекорды,
-- входная тренировка, журнал. Выход, сброс данных или новый телефон её не обнуляют.
CREATE TABLE "TrainingState" (
    "userId" UUID NOT NULL,
    "data" JSONB NOT NULL,
    "bytes" INTEGER NOT NULL,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "TrainingState_pkey" PRIMARY KEY ("userId")
);

ALTER TABLE "TrainingState" ADD CONSTRAINT "TrainingState_userId_fkey"
    FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
