# IronRise

Фитнес-RPG: тренировки с проверкой пульсом растят игрового героя; дуэли, лиги, сезоны, друзья.
Разработчик один, Windows, Android (Mac нет). Общение и тексты в приложении — по-русски.

## Структура

- `app/` — Flutter (Riverpod 3, go_router, аватар на CustomPainter 200×400). Тесты: `flutter test` из `app/`.
- `server/` — NestJS + Prisma 7 + Postgres, Zod, jest (`npm test`). Чистая игровая логика — `server/src/game`.
  Миграции пишутся руками в `server/prisma/migrations/<timestamp>_name/migration.sql`, применяются при старте контейнера.
- `watch/wearos/` — приложение Wear OS (Kotlin, Gradle): пульс через SensorManager + wake lock, Data Layer с телефоном.
- `site/` — лендинг ironrise.ru (раздаёт Caddy на том же VPS).
- `shared/exercises.json`, `shared/banwords.json`, `tools/` — источники и генераторы. `docs/` — план, бэклог, деплой, тексты магазина, Роспатент.

## Сгенерированные файлы (руками не править — хук заблокирует)

- `app/lib/game/exercise_data.dart`, `server/src/game/exercise-data.ts` ← `shared/exercises.json` и техника `shared/technique/ru.json`, `py -I tools/gen_exercises.py`
- `app/lib/game/banwords_data.dart`, `server/src/game/banwords-data.ts` ← `shared/banwords.json` (фильтр ников), `py -I tools/gen_banwords.py`
- `server/src/legal/privacy-text.ts`, `docs/PRIVACY.md` ← `app/lib/legal/privacy_policy.dart`, из `app/`: `dart run tool/gen_privacy.dart`
- `server/src/generated/**` ← `server/prisma/schema.prisma`, `npx prisma generate`

## Правила

- Главные вкладки (`/`, `/duels`, `/rating`) помещаются на экран без прокрутки; `app/test/ui_layout_test.dart` это проверяет.
- Анализ и тяжёлые расчёты — на телефоне; сервер хранит только нужное и сводки (масштаб, 152-ФЗ).
- Пульс — только с отдельного согласия на данные о здоровье.
- Одна версия у телефона и часов — `version:` в `app/pubspec.yaml`; часы: versionCode = 1 000 000 + build.
- Изменил тексты политики — обнови дату `privacyPolicyUpdated` и перегенерируй копии.
- Коммиты маленькие, push в `origin` (github ZiFlux/ironrise, ветка master).
- Чужие персонажи, спортсмены, бренды — только под созвучными пародийными именами,
  без оригинальных имён, логотипов и точной копии облика (наборы, ауры, боссы, маскоты).
- Безопасность — сразу, а не потом: новый эндпоинт или таблица — проверка прав (только свои
  данные), валидация Zod с лимитами, числа и награды считает сервер (клиенту не верим),
  транзакция с блокировкой там, где начисления, лимит частоты для дорогих и чувствительных
  запросов. Нашёл дыру по ходу — закрыть или записать в бэклог с пометкой «безопасность».
- Сила героя растёт только от тренировок. Платные ауры — уникальный навык (украсть,
  скопировать, отразить, снять бафф) и эффект; усиление небольшое, убирает часть
  случайности, а не гарантирует победу. Запуская их, поправить FAQ и описание (`docs/store/listing.md`).
- Новые собираемые данные (статистика, сон, ЛФК-анкета) — сначала в политику
  конфиденциальности: что, зачем, срок хранения. Подробная статистика хранится, пока
  есть аккаунт (собираем базу для улучшения алгоритмов), и удаляется вместе с ним.
- Сон — без дополнительных приложений: Health Connect → Sleep API Google Play Services →
  включения экрана и зарядка; без постоянного фонового сервиса.

## Сборки и выкладка

- DEV: debug-сборка `com.ironrise.ironrise.dev` против локального сервера (`docker compose up -d --build api` в `server/`, `adb reverse`).
- Бета: `/beta` (release APK в папку «IronRise — управление» на рабочем столе + установка на телефон).
- RuStore: Claude готовит версию, APK и `docs/store/whats-new-<x.y.z>.txt`; выкладывает владелец батником «Выложить в RuStore.bat» в папке управления (`tools/rustore_publish.mjs`, ключ в `~/.ironrise/rustore_key.json`, в репозиторий не класть).
- Сервер и сайт: `/deploy` (`server/deploy/push.ps1`, запускать из `server/`).

## Окружение и грабли

- Python — `py` (не `python`); свои скрипты класть во временную папку и запускать `py -I script.py`.
- В heredoc и Python-строках обратные слэши ломаются — пути писать через `/` или править через Edit.
- Git Bash превращает аргументы вида `/onboarding` в пути: `MSYS_NO_PATHCONV=1`.
- `dart format` запускается хуком после каждой правки .dart — перед повторной правкой перечитай файл.
- adb: `$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe`. gh: `C:\Program Files\GitHub CLI\gh.exe`.
- npm медленный; TypeScript закреплён на 6.
