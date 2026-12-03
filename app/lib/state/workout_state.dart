import '../game/circuit_rest.dart';
import 'rest_state.dart';

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../game/anti_fraud.dart';
import '../game/muscles.dart';
import '../game/exercise_catalog.dart';
import '../game/game_config.dart';
import '../game/program.dart';
import '../game/set_effort.dart';
import '../game/streak_rewards.dart';
import '../game/warmup.dart';
import '../game/workout.dart';
import '../net/api_client.dart';
import 'account_state.dart';
import 'consent_state.dart';
import 'health_state.dart';
import 'heart_rate_state.dart';
import 'program_state.dart';
import 'records_state.dart';
import 'training_log.dart';
import 'providers.dart';

const _sessionKey = 'workout_session_v1';
const _warmupVolumeKey = 'warmup_volume_v1';

/// Выбранный объём разминки; убрать её совсем нельзя (п. 154).
class WarmupVolumeNotifier extends Notifier<WarmupVolume> {
  @override
  WarmupVolume build() =>
      WarmupVolume.values.asNameMap()[ref
          .read(prefsProvider)
          .getString(_warmupVolumeKey)] ??
      WarmupVolume.standard;

  Future<void> set(WarmupVolume volume) async {
    state = volume;
    await ref.read(prefsProvider).setString(_warmupVolumeKey, volume.name);
  }
}

final warmupVolumeProvider =
    NotifierProvider<WarmupVolumeNotifier, WarmupVolume>(
      WarmupVolumeNotifier.new,
    );

/// Только что завершённая тренировка: что было до неё — чтобы вернуться (3 минуты, один раз).
const _undoKey = 'workout_undo_v1';

/// Сколько после «Завершить» можно вернуться к тренировке (сервер даёт с запасом).
const workoutUndoWindow = Duration(minutes: 3);

/// Тренировку уже возвращали (начало сессии): второй раз «Вернуться» не даём (п. 161).
const _resumedKey = 'workout_resumed_v1';

/// Что меняет завершение тренировки на телефоне: герой, план, рекорды, журнал.
const _undoPrefs = ['hero_v1', 'program_v1', 'records_v1', 'training_log_v1'];

/// Текущая тренировка. null — тренировка не начата.
/// Каждое изменение сохраняется, поэтому подходы переживают закрытие приложения.
class WorkoutNotifier extends Notifier<WorkoutSession?> {
  @override
  WorkoutSession? build() {
    final raw = ref.read(prefsProvider).getString(_sessionKey);
    if (raw == null) return null;
    try {
      return WorkoutSession.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  /// Сегодня силовая уже была: вторую не начать (лимит, как на сервере).
  bool get _doneToday => doneToday(
    ref.read(trainingLogProvider),
    WorkoutKind.strength,
    DateTime.now(),
  );

  List<String> _warmupFor(List<Exercise> exercises) => [
    for (final m in Warmup.forExercises(
      exercises,
      ref.read(programProvider).equipment,
      volume: ref.read(warmupVolumeProvider),
    ))
      m.id,
  ];

  /// Другой объём разминки (п. 154): состав пересобирается, отметки сделанного
  /// у оставшихся движений сохраняются. Выбор запоминается на следующие тренировки.
  Future<void> setWarmupVolume(WarmupVolume volume) async {
    await ref.read(warmupVolumeProvider.notifier).set(volume);
    final session = state;
    if (session == null) return;
    final warmup = _warmupFor([for (final e in session.entries) e.exercise]);
    _save(
      session.copyWith(
        warmup: warmup,
        warmupDone: session.warmupDone.where(warmup.contains).toSet(),
      ),
    );
  }

  /// Заменить движение разминки похожим (п. 154).
  void swapWarmup(String fromId, String toId) {
    final session = state;
    if (session == null) return;
    _save(
      session.copyWith(
        warmup: [for (final id in session.warmup) id == fromId ? toId : id],
        warmupDone: {...session.warmupDone}..remove(fromId),
      ),
    );
  }

  void start() {
    if (state != null || _doneToday) return;
    _save(
      WorkoutSession(startedAt: DateTime.now(), warmup: _warmupFor(const [])),
    );
    ref.read(heartRateProvider.notifier).startWatch();
  }

  /// Тренировка по программе: упражнения дня уже добавлены, у каждого — цель.
  void startPlanned(ProgramDay day) {
    if (state != null || _doneToday) return;
    _save(
      WorkoutSession(
        startedAt: DateTime.now(),
        planDayId: day.id,
        warmup: _warmupFor([for (final e in day.exercises) e.exercise]),
        entries: [
          for (final plan in day.exercises)
            ExerciseEntry(exercise: plan.exercise, plan: plan),
        ],
      ),
    );
    ref.read(heartRateProvider.notifier).startWatch();
  }

  /// Отдельный комплекс отработки (skill_practice.dart): вне плана, у каждого
  /// подводящего — цель. Засчитывается в отработку после завершения.
  void startPractice(List<PlannedExercise> drills) {
    if (state != null || _doneToday || drills.isEmpty) return;
    _save(
      WorkoutSession(
        startedAt: DateTime.now(),
        warmup: _warmupFor([for (final e in drills) e.exercise]),
        entries: [
          for (final plan in drills)
            ExerciseEntry(exercise: plan.exercise, plan: plan),
        ],
      ),
    );
    ref.read(heartRateProvider.notifier).startWatch();
  }

  /// Отметить движение разминки сделанным (или снять отметку).
  void toggleWarmup(String moveId) {
    final session = state;
    if (session == null) return;
    final done = {...session.warmupDone};
    done.contains(moveId) ? done.remove(moveId) : done.add(moveId);
    _save(session.copyWith(warmupDone: done));
  }

  void setReserve(int entryIndex, bool hadReserve) =>
      _updateEntry(entryIndex, (entry) => entry.withReserve(hadReserve));

  void addExercise(Exercise exercise) {
    final session = state;
    if (session == null) return;
    if (session.entries.any((e) => e.exercise.id == exercise.id)) return;
    _save(
      session.copyWith(
        entries: [
          ...session.entries,
          ExerciseEntry(exercise: exercise),
        ],
      ),
    );
  }

  /// Метка в журнал тренировки (п. 106): открыто упражнение, отдых кончился или пропущен.
  void mark(WorkoutEventKind kind, {String? exerciseId}) {
    final session = state;
    if (session == null) return;
    _save(session.withEvent(kind, exerciseId: exerciseId));
  }

  void logSet(int entryIndex, SetRecord set) => _updateEntry(
    entryIndex,
    (entry) => entry.withSet(
      SetRecord(
        weight: set.weight,
        reps: set.reps,
        at: set.at ?? DateTime.now(),
      ),
    ),
  );

  void undoLastSet(int entryIndex) =>
      _updateEntry(entryIndex, (entry) => entry.withoutLastSet());

  /// «Не получается» (п. 80): упражнение без подходов меняется на [to] с тем же
  /// планом; если подходы уже были — они остаются, а [to] встаёт следом с
  /// оставшимися подходами плана.
  void swapExercise(int entryIndex, Exercise to) {
    final session = state;
    if (session == null) return;
    if (session.entries.any((e) => e.exercise.id == to.id)) return;
    final entries = [...session.entries];
    final from = entries[entryIndex];
    final plan = from.plan;
    if (from.sets.isEmpty) {
      entries[entryIndex] = ExerciseEntry(
        exercise: to,
        plan: plan?.copyWith(exerciseId: to.id),
      );
    } else {
      final left = plan == null ? 0 : plan.sets - from.sets.length;
      entries.insert(
        entryIndex + 1,
        ExerciseEntry(
          exercise: to,
          plan: plan != null && left > 0
              ? plan.copyWith(exerciseId: to.id, sets: left)
              : null,
        ),
      );
    }
    _save(session.copyWith(entries: entries));
  }

  void removeExercise(int entryIndex) {
    final session = state;
    if (session == null) return;
    _save(
      session.copyWith(entries: [...session.entries]..removeAt(entryIndex)),
    );
  }

  void cancel() {
    _save(null);
    ref.read(heartRateProvider.notifier).stopWatch();
  }

  /// Закрыть тренировку, проверить пульс, начислить герою итог.
  Future<WorkoutSummary?> finish() async {
    final session = state;
    final hero = ref.read(heroProvider);
    if (session == null || hero == null || session.totalSets == 0) return null;

    final finishedAt = DateTime.now();
    // Снимок до тренировки: завершил случайно — можно вернуться (resumeFinished).
    final prefs = ref.read(prefsProvider);
    final before = {for (final k in _undoPrefs) k: prefs.getString(k)};
    final clientId = newClientId();
    ref.read(heartRateProvider.notifier).stopWatch();
    final live = ref
        .read(heartRateProvider.notifier)
        .samplesBetween(session.startedAt, finishedAt);
    // Пульс не транслировался по Bluetooth — берём записанный часами (Health Connect).
    // Без согласия на данные о здоровье пульс не используется вовсе.
    final pulse = !ref.read(healthConsentProvider).allowsPulse
        ? live.take(0).toList()
        : live.isNotEmpty
        ? live
        : await ref
              .read(healthProvider.notifier)
              .heartRateBetween(session.startedAt, finishedAt);
    final report = AntiFraud.check(
      session: session,
      pulse: pulse,
      finishedAt: finishedAt,
      restingHeartRate: hero.restingHeartRate,
      unverified: hero.unverifiedValidity,
    );
    final boosters = hero.boosters;
    // Бустеры за серию: опыт ×1,5 и монеты ×2 — по одному на тренировку.
    final summary = boostedSummary(
      WorkoutScoring.summarize(
        session: session,
        xpBefore: hero.xp,
        validity: report.value,
        validityReport: report,
        finishedAt: finishedAt,
      ),
      hero.xp,
      xp: boosters.xp > 0,
      coins: boosters.coins > 0,
      comeback:
          hero.lastActiveDay != null && hero.currentStreak(finishedAt) == 0,
    );
    final streak = await ref
        .read(heroProvider.notifier)
        .applyWorkout(
          summary,
          finishedAt,
          muscles: MuscleMath.pointsOf([
            for (final e in session.entries)
              (exerciseId: e.exercise.id, sets: e.sets.length),
          ], summary.validity),
          usedBoosters: !boosters.isEmpty,
          grantStreak: !ref.read(accountProvider).signedIn,
        );
    ref.read(lastStreakRewardProvider.notifier).show(streak);
    ref.read(lastSummaryProvider.notifier).show(summary);
    ref
        .read(lastCircuitProvider.notifier)
        .show(
          session.entries.any(
            (e) => e.sets.isNotEmpty && isConditioning(e.exercise),
          ),
        );
    ref
        .read(lastSetEffortProvider.notifier)
        .show(
          SetEffortAnalysis.of(
            session,
            pulse,
            restingHr: hero.restingHeartRate,
            maxHr: hero.maxHeartRate,
          ),
        );
    await _applyProgram(session, summary);
    await ref.read(recordsProvider.notifier).record(session, finishedAt);
    final hr = pulseSummary(pulse);
    await ref
        .read(trainingLogProvider.notifier)
        .add(
          LoggedWorkout(
            at: finishedAt,
            kind: WorkoutKind.strength,
            duration: finishedAt.difference(session.startedAt),
            xp: summary.totalXp,
            coins: summary.coins,
            verified: summary.isVerified,
            exercises: [
              for (final e in session.entries)
                if (e.sets.isNotEmpty) (id: e.exercise.id, sets: e.sets),
            ],
            gains: {for (final g in summary.gains) g.part: g.xp},
            avgHr: hr.avg,
            maxHr: hr.max,
          ),
        );
    _save(null);
    // Вернуться можно один раз: уже возвращённую тренировку завершаем насовсем.
    final resumedOnce =
        prefs.getString(_resumedKey) == session.startedAt.toIso8601String();
    await prefs.remove(_resumedKey);
    if (resumedOnce) {
      await prefs.remove(_undoKey);
    } else {
      await prefs.setString(
        _undoKey,
        jsonEncode({
          'at': finishedAt.toIso8601String(),
          'clientId': clientId,
          'session': session.toJson(),
          'prefs': before,
        }),
      );
    }
    // Не ждём сети: итог уже на экране, отправка идёт в фоне.
    ref
        .read(accountProvider.notifier)
        .enqueueStrength(session, finishedAt, pulse, clientId: clientId);
    return summary;
  }

  Map<String, dynamic>? _readUndo() {
    final raw = ref.read(prefsProvider).getString(_undoKey);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Сколько ещё можно вернуться к завершённой тренировке; null — нельзя.
  Duration? undoLeft([DateTime? now]) {
    final at = DateTime.tryParse(_readUndo()?['at'] as String? ?? '');
    if (at == null) return null;
    final left = at.add(workoutUndoWindow).difference(now ?? DateTime.now());
    return left > Duration.zero ? left : null;
  }

  /// «Вернуться к тренировке»: завершил случайно. Тренировка ещё в очереди —
  /// снимаем её; уже на сервере — сервер откатывает начисления. Потом герой,
  /// план, рекорды и журнал — как до «Завершить», подходы снова на экране.
  /// null — получилось, иначе — почему нет.
  Future<String?> resumeFinished() async {
    final undo = _readUndo();
    final prefs = ref.read(prefsProvider);
    if (undo == null || undoLeft() == null || state != null) {
      await prefs.remove(_undoKey);
      return 'Вернуться можно один раз и только в первые 3 минуты';
    }
    final clientId = undo['clientId'] as String;
    final account = ref.read(accountProvider.notifier);
    Map<String, dynamic>? serverHero;
    if (ref.read(accountProvider).signedIn &&
        !await account.dropQueued(clientId)) {
      try {
        final r = await ref.read(apiProvider).post('/v1/workouts/undo', {
          'clientId': clientId,
        });
        serverHero = Map<String, dynamic>.from(r['hero'] as Map);
      } on ApiException catch (e) {
        if (e.isNetwork) return 'Тренировка уже на сервере — нужна сеть';
        if (e.status == 409) return 'Прошло больше 3 минут';
        if (e.status == 404)
          return 'Тренировка ещё отправляется — попробуй через пару секунд';
        return e.message;
      }
    }
    final saved = Map<String, dynamic>.from(undo['prefs'] as Map);
    for (final k in _undoPrefs) {
      final v = saved[k] as String?;
      v == null ? await prefs.remove(k) : await prefs.setString(k, v);
    }
    ref
      ..invalidate(heroProvider)
      ..invalidate(programProvider)
      ..invalidate(recordsProvider)
      ..invalidate(trainingLogProvider);
    if (serverHero != null) {
      await ref.read(heroProvider.notifier).applyServer(serverHero);
    }
    await prefs.remove(_undoKey);
    final session = WorkoutSession.fromJson(
      Map<String, dynamic>.from(undo['session'] as Map),
    );
    await prefs.setString(_resumedKey, session.startedAt.toIso8601String());
    _save(session);
    return null;
  }

  /// Рабочие веса на следующий раз и бонус монет за тренировку по плану.
  Future<void> _applyProgram(
    WorkoutSession session,
    WorkoutSummary summary,
  ) async {
    if (session.planDayId == null) {
      // Вне плана: подводящие считаются отработкой (skill_practice.dart).
      await ref.read(programProvider.notifier).recordPractice(session);
      ref.read(lastPlanResultProvider.notifier).show(null);
      return;
    }
    final applied = await ref
        .read(programProvider.notifier)
        .applyWorkout(session);
    final bonus = session.planCompleted
        ? (summary.coins * GameConfig.planCoinBonus).round()
        : 0;
    if (bonus > 0) await ref.read(heroProvider.notifier).addCoins(bonus);
    ref
        .read(lastPlanResultProvider.notifier)
        .show(
          PlanResult(
            changes: applied.changes,
            bonusCoins: bonus,
            levelUps: applied.levelUps,
            skillsLearned: applied.skillsLearned,
            skillsRetry: applied.skillsRetry,
          ),
        );
  }

  void _updateEntry(int index, ExerciseEntry Function(ExerciseEntry) change) {
    final session = state;
    if (session == null) return;
    final entries = [...session.entries];
    entries[index] = change(entries[index]);
    _save(session.copyWith(entries: entries));
  }

  void _save(WorkoutSession? session) {
    state = session;
    final prefs = ref.read(prefsProvider);
    session == null
        ? prefs.remove(_sessionKey)
        : prefs.setString(_sessionKey, jsonEncode(session.toJson()));
  }
}

final workoutProvider = NotifierProvider<WorkoutNotifier, WorkoutSession?>(
  WorkoutNotifier.new,
);

/// Итог последней тренировки для экрана итогов.
class LastSummaryNotifier extends Notifier<WorkoutSummary?> {
  @override
  WorkoutSummary? build() => null;

  void show(WorkoutSummary summary) => state = summary;
}

final lastSummaryProvider =
    NotifierProvider<LastSummaryNotifier, WorkoutSummary?>(
      LastSummaryNotifier.new,
    );

/// Пульс по подходам последней силовой — для экрана итогов. null — нет данных.
class LastSetEffortNotifier extends Notifier<SetEffortAnalysis?> {
  @override
  SetEffortAnalysis? build() => null;

  void show(SetEffortAnalysis? analysis) => state = analysis;
}

final lastSetEffortProvider =
    NotifierProvider<LastSetEffortNotifier, SetEffortAnalysis?>(
      LastSetEffortNotifier.new,
    );
