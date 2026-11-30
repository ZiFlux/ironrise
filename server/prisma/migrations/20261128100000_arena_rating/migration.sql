-- Арена (docs/DUELS_2.md): рейтинг бойца по Эло и число рейтинговых боёв.
ALTER TABLE "Profile" ADD COLUMN "arenaRating" INTEGER NOT NULL DEFAULT 1000;
ALTER TABLE "Profile" ADD COLUMN "arenaFights" INTEGER NOT NULL DEFAULT 0;
CREATE INDEX "Profile_arenaRating_idx" ON "Profile"("arenaRating");
