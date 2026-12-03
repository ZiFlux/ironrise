import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../avatar/avatar_look.dart';
import '../game/body_part.dart';
import '../game/exercise_catalog.dart';
import '../game/exercise_ladder.dart';
import '../game/program.dart';
import '../game/session_builder.dart';
import '../game/skill_practice.dart';
import '../game/workout_variant.dart';
import '../game/training_format.dart';
import '../game/wellbeing.dart';
import '../game/workout.dart';
import 'hero.dart';
import 'providers.dart';

const _programKey = 'program_v1';

/// Программа тренировок пользователя: где тренируется, какой день следующий,
/// рабочие веса по упражнениям.
class UserProgram {
  const UserProgram({
    this.equipment = Equipment.gym,
    this.nextDayIndex = 0,
    this.completedWorkouts = 0,
    this.progress = const {},
    this.hardInARow = 0,
    this.easeNext = false,
    this.painReports = const [],
    this.levels = const {},
    this.easyInARow = 0,
    this.boostNext = false,
    this.disliked = const {},
    this.rhythmTrial = false,
    this.variantOverride,
    this.overrideAt = -1,
    this.skillGoals = const {},
  });

  /// Упражнения, которые учимся делать (skill_practice.dart): id → отработка.
  final Map<String, SkillGoal> skillGoals;

  /// Средний уровень попробовал периодизацию опытных (волна недель).
  final bool rhythmTrial;

  /// Вид, выбранный на ближайшую тренировку вместо ритма; действует, пока
  /// [completedWorkouts] == [overrideAt].
  final WorkoutVariant? variantOverride;
  final int overrideAt;

  final Equipment equipment;
  final int nextDayIndex;
  final int completedWorkouts;
  final Map<String, ExerciseProgress> progress;

  /// Сколько тренировок подряд человек отметил «тяжело».
  final int hardInARow;

  /// Следующая тренировка по плану облегчена.
  final bool easeNext;
  final List<PainReport> painReports;

  /// Ступень в каждом движении (pattern → 1–3): лесенка «проще → сложнее».
  final Map<String, int> levels;

  /// Сколько тренировок подряд человек отметил «легко».
  final int easyInARow;

  /// Следующая тренировка по плану усилена: на подход больше.
  final bool boostNext;

  /// Упражнения, которые «не зашли»: id → когда отмечено. Месяц их заменяем.
  final Map<String, DateTime> disliked;

  Set<String> dislikedNow(DateTime now) => {
    for (final e in disliked.entries)
      if (now.difference(e.value).inDays < Wellbeing.dislikeDays) e.key,
  };

  int levelOf(String pattern, {required int start}) => ExerciseLadder.levelOf(
    pattern,
    levels: levels,
    progress: progress,
    start: start,
  );

  ProgramPhase get phase => ProgramPhase.after(completedWorkouts);

  /// Фаза для уровня: «Старт» (освоить технику) — только новичкам.
  ProgramPhase phaseFor(TrainingLevel level) =>
      level == TrainingLevel.novice ? phase : ProgramPhase.base;

  /// Дни программы: 6–8 упражнений под уровень, подходы — под недельную норму
  /// мышц (session_builder.dart). «Старт» новичка — всё тело, 2 подхода.
  /// Дни программы по стилю игрока и числу дней (TRAINING_SYSTEM.md 14).
  /// [adjacent] — среди дней графика есть соседние.
  List<ProgramDay> days(
    int sessionsPerWeek, {
    TrainingFormat format = TrainingFormat.custom,
    bool adjacent = false,
    List<int>? weekdays,
    TrainingLevel level = TrainingLevel.novice,
    BodyPart? lagging,
    Goal? goal,
    bool female = false,
  }) {
    final start = phaseFor(level) == ProgramPhase.start;
    return SessionBuilder.days(
      level: level,
      sessionsPerWeek: sessionsPerWeek,
      equipment: equipment,
      stepOf: (pattern) => levelOf(pattern, start: level.startStep),
      format: format,
      adjacent: adjacent,
      weekdays: weekdays,
      start: start,
      lagging: start ? null : lagging,
      goal: goal,
      female: female,
    );
  }

  /// Зоны, которые сейчас бережём после «болит».
  Set<PainZone> avoidedZones(DateTime now) => {
    for (final r in painReports)
      if (now.difference(r.at).inDays < Wellbeing.avoidDays) r.zone,
  };

  /// План на сегодня: день фазы, точечное упражнение на отстающую часть («База»),
  /// облегчение и больные зоны.
  AdaptedDay planFor({
    required DateTime now,
    required int sessionsPerWeek,
    BodyPart? lagging,
    TrainingLevel level = TrainingLevel.novice,
    TrainingFormat format = TrainingFormat.custom,
    bool adjacent = false,
    List<int>? weekdays,
    Goal? goal,
    bool female = false,
  }) {
    final all = days(
      sessionsPerWeek,
      format: format,
      adjacent: adjacent,
      weekdays: weekdays,
      goal: goal,
      level: level,
      lagging: lagging,
      female: female,
    );
    final planned = Periodization.planned(
      level: level,
      trial: rhythmTrial,
      completedWorkouts: completedWorkouts,
      sessionsPerWeek: sessionsPerWeek,
    );
    final variant = overrideAt == completedWorkouts
        ? variantOverride ?? planned
        : planned;
    final day = SkillPractice.apply(
      Periodization.apply(all[nextDayIndex % all.length], variant, level),
      goals: skillGoals,
      now: now,
      equipment: equipment,
      excluded: dislikedNow(now),
      female: female,
    );
    return Wellbeing.adapt(
      day,
      ease: easeNext,
      boost: boostNext,
      avoid: avoidedZones(now),
      disliked: dislikedNow(now),
      equipment: equipment,
      female: female,
    ).withVariant(variant);
  }

  ExerciseProgress progressOf(String exerciseId) =>
      progress[exerciseId] ?? const ExerciseProgress();

  UserProgram copyWith({
    Equipment? equipment,
    int? nextDayIndex,
    int? completedWorkouts,
    Map<String, ExerciseProgress>? progress,
    int? hardInARow,
    bool? easeNext,
    List<PainReport>? painReports,
    Map<String, int>? levels,
    int? easyInARow,
    bool? boostNext,
    Map<String, DateTime>? disliked,
    bool? rhythmTrial,
    WorkoutVariant? variantOverride,
    int? overrideAt,
    Map<String, SkillGoal>? skillGoals,
  }) => UserProgram(
    skillGoals: skillGoals ?? this.skillGoals,
    rhythmTrial: rhythmTrial ?? this.rhythmTrial,
    variantOverride: variantOverride ?? this.variantOverride,
    overrideAt: overrideAt ?? this.overrideAt,
    levels: levels ?? this.levels,
    easyInARow: easyInARow ?? this.easyInARow,
    boostNext: boostNext ?? this.boostNext,
    disliked: disliked ?? this.disliked,
    equipment: equipment ?? this.equipment,
    nextDayIndex: nextDayIndex ?? this.nextDayIndex,
    completedWorkouts: completedWorkouts ?? this.completedWorkouts,
    progress: progress ?? this.progress,
    hardInARow: hardInARow ?? this.hardInARow,
    easeNext: easeNext ?? this.easeNext,
    painReports: painReports ?? this.painReports,
  );

  Map<String, dynamic> toJson() => {
    'equipment': equipment.name,
    'nextDayIndex': nextDayIndex,
    'completedWorkouts': completedWorkouts,
    'progress': {for (final e in progress.entries) e.key: e.value.toJson()},
    'hardInARow': hardInARow,
    'easeNext': easeNext,
    'painReports': [for (final r in painReports) r.toJson()],
    'levels': levels,
    'easyInARow': easyInARow,
    'boostNext': boostNext,
    'disliked': {
      for (final e in disliked.entries) e.key: e.value.toIso8601String(),
    },
    'rhythmTrial': rhythmTrial,
    'variantOverride': variantOverride?.name,
    'overrideAt': overrideAt,
    'skillGoals': {for (final e in skillGoals.entries) e.key: e.value.toJson()},
  };

  factory UserProgram.fromJson(Map<String, dynamic> j) => UserProgram(
    equipment: Equipment.values.byName(j['equipment']),
    nextDayIndex: j['nextDayIndex'] ?? 0,
    completedWorkouts: j['completedWorkouts'] ?? 0,
    progress: {
      for (final e in (j['progress'] as Map<String, dynamic>? ?? {}).entries)
        e.key: ExerciseProgress.fromJson(e.value),
    },
    hardInARow: j['hardInARow'] ?? 0,
    easeNext: j['easeNext'] ?? false,
    painReports: [
      for (final r in j['painReports'] as List? ?? const [])
        PainReport.fromJson(r),
    ],
    levels: {
      for (final e in (j['levels'] as Map? ?? const {}).entries)
        e.key as String: (e.value as num).toInt(),
    },
    easyInARow: j['easyInARow'] ?? 0,
    boostNext: j['boostNext'] ?? false,
    disliked: {
      for (final e in (j['disliked'] as Map? ?? const {}).entries)
        e.key as String: DateTime.parse(e.value as String),
    },
    rhythmTrial: j['rhythmTrial'] ?? false,
    variantOverride: switch (j['variantOverride']) {
      final String name => WorkoutVariant.values.asNameMap()[name],
      _ => null,
    },
    overrideAt: j['overrideAt'] ?? -1,
    skillGoals: {
      for (final e in (j['skillGoals'] as Map? ?? const {}).entries)
        if (ExerciseCatalog.tryById(e.key as String) != null)
          e.key: SkillGoal.fromJson(e.key, e.value as Map<String, dynamic>),
    },
  );
}

class PainReport {
  const PainReport(this.zone, this.at);

  final PainZone zone;
  final DateTime at;

  Map<String, dynamic> toJson() => {
    'zone': zone.name,
    'at': at.toIso8601String(),
  };

  factory PainReport.fromJson(Map<String, dynamic> j) =>
      PainReport(PainZone.values.byName(j['zone']), DateTime.parse(j['at']));
}

/// Что приложение ответило на самочувствие.
class WellbeingResponse {
  const WellbeingResponse({
    required this.feeling,
    this.zone,
    this.easeNext = false,
    this.boostNext = false,
    this.repeatedPain = false,
    this.plan,
    this.kind,
  });

  final Feeling feeling;
  final PainZone? zone;

  /// Как болит (п. 81); null — не спрашивали.
  final PainKind? kind;

  /// Следующая тренировка будет облегчена.
  final bool easeNext;

  /// Следующая тренировка будет усилена.
  final bool boostNext;

  /// Боль в этой зоне уже была недавно.
  final bool repeatedPain;

  /// План следующей тренировки после изменений.
  final AdaptedDay? plan;
}

/// Итог по программе для экрана итогов: что изменится в следующий раз.
class PlanResult {
  const PlanResult({
    required this.changes,
    required this.bonusCoins,
    this.levelUps = const [],
    this.skillsLearned = const [],
    this.skillsRetry = const [],
  });

  /// Проверка отработки прошла: упражнение получается.
  final List<String> skillsLearned;

  /// Проверка не прошла: ещё две недели отработки.
  final List<String> skillsRetry;

  final List<ProgressChange> changes;
  final int bonusCoins;

  /// Освоенные упражнения: со следующей тренировки — вариант сложнее.
  final List<LevelUp> levelUps;
}

class ProgramNotifier extends Notifier<UserProgram> {
  @override
  UserProgram build() {
    final raw = ref.read(prefsProvider).getString(_programKey);
    if (raw == null) return const UserProgram();
    try {
      return UserProgram.fromJson(jsonDecode(raw));
    } catch (_) {
      return const UserProgram();
    }
  }

  /// Стартовые веса по оценке в зале (п. 158): только там, где вес ещё не
  /// подобран, — набранный тренировками прогресс не трогаем.
  Future<void> seedWeights(Map<String, double> weights) {
    final progress = {...state.progress};
    var changed = false;
    for (final e in weights.entries) {
      if (!state.progressOf(e.key).isCalibrating) continue;
      progress[e.key] = ExerciseProgress(workingWeight: e.value);
      changed = true;
    }
    return changed ? _save(state.copyWith(progress: progress)) : Future.value();
  }

  Future<void> setEquipment(Equipment equipment) =>
      _save(state.copyWith(equipment: equipment, nextDayIndex: 0));

  /// Записать результат тренировки по плану: рабочие веса, ступени движений
  /// и следующий день.
  Future<
    ({
      List<ProgressChange> changes,
      List<LevelUp> levelUps,
      List<String> skillsLearned,
      List<String> skillsRetry,
    })
  >
  applyWorkout(WorkoutSession session) async {
    if (session.planDayId == null) {
      await recordPractice(session);
      return (
        changes: <ProgressChange>[],
        levelUps: <LevelUp>[],
        skillsLearned: <String>[],
        skillsRetry: <String>[],
      );
    }
    // Проверки отработки (через две недели): получилось — отработка закончена.
    final now = DateTime.now();
    final goals = {...state.skillGoals};
    final learned = <String>[];
    final retry = <String>[];
    for (final entry in session.entries) {
      final plan = entry.plan;
      if (plan == null || plan.skillRole != SkillRole.check) continue;
      final goal = goals[plan.exerciseId];
      if (goal == null) continue;
      switch (SkillPractice.checkPassed(plan, [
        for (final s in entry.sets) s.reps,
      ])) {
        case true:
          goals.remove(plan.exerciseId);
          learned.add(entry.exercise.name);
        case false:
          goals[plan.exerciseId] = goal.copyWith(
            since: now,
            checks: goal.checks + 1,
          );
          retry.add(entry.exercise.name);
        case null:
          break;
      }
    }
    final progress = {...state.progress};
    final changes = <ProgressChange>[];
    for (final entry in session.entries) {
      final plan = entry.plan;
      if (plan == null || entry.sets.isEmpty) continue;
      final change = DoubleProgression.next(
        plan: plan,
        current: state.progressOf(plan.exerciseId),
        sets: entry.sets,
        // Не ответил — считаем, что запас был: отказ от вопроса не тормозит прогресс.
        hadReserve: entry.hadReserve ?? true,
      );
      progress[plan.exerciseId] = change.after;
      changes.add(change);
    }
    final levels = {...state.levels};
    final levelUps = <LevelUp>[];
    final hero = ref.read(heroProvider);
    final start = startLevelOf(hero);
    for (final change in changes) {
      final exercise = change.plan.exercise;
      final pattern = exercise.pattern;
      final level = ExerciseLadder.levelOf(
        pattern,
        levels: levels,
        progress: progress,
        start: start,
      );
      // Ступень растёт с того варианта, на котором человек сейчас.
      if (exercise.difficulty < level || level >= ExerciseLadder.maxLevel) {
        continue;
      }
      if (level + 1 >= ExerciseLadder.maxLevel &&
          state.completedWorkouts < ExerciseLadder.workoutsBeforeTopLevel) {
        continue;
      }
      final harder = ExerciseLadder.harderThan(exercise, state.equipment);
      if (harder == null) continue;
      final ok = ExerciseLadder.mastered(
        exercise,
        change.after,
        bodyweightKg: hero?.body.weightKg,
        female: hero?.body.sex == Sex.female,
      );
      if (!ok) continue;
      levels[pattern] = level + 1;
      levelUps.add((from: exercise.name, to: harder.name));
    }
    await _save(
      state.copyWith(
        levels: levels,
        progress: progress,
        nextDayIndex: state.nextDayIndex + 1,
        completedWorkouts:
            state.completedWorkouts + (session.planCompleted ? 1 : 0),
        // Облегчённая или усиленная тренировка сделана — дальше обычный план.
        easeNext: false,
        boostNext: false,
        skillGoals: goals,
      ),
    );
    return (
      changes: changes,
      levelUps: levelUps,
      skillsLearned: learned,
      skillsRetry: retry,
    );
  }

  /// Учиться делать упражнение: замена и подводящие в плане, проверка через
  /// две недели. Уже учимся — отсчёт начинается заново.
  Future<void> learnSkill(String exerciseId) {
    final goals = {...state.skillGoals};
    final now = DateTime.now();
    goals[exerciseId] =
        goals[exerciseId]?.copyWith(since: now) ??
        SkillGoal(exerciseId: exerciseId, since: now);
    return _save(state.copyWith(skillGoals: goals));
  }

  /// Перестать отрабатывать: упражнение возвращается в план как есть.
  Future<void> dropSkill(String exerciseId) {
    final goals = {...state.skillGoals}..remove(exerciseId);
    return _save(state.copyWith(skillGoals: goals));
  }

  /// Тренировка вне плана с подводящими — отработка: в ближайшую неделю
  /// в тренировки по плану пойдёт только замена, без комплекса.
  Future<void> recordPractice(WorkoutSession session) async {
    if (session.planDayId != null || state.skillGoals.isEmpty) return;
    final done = {
      for (final e in session.entries)
        if (e.sets.isNotEmpty) e.exercise.id,
    };
    final now = DateTime.now();
    var changed = false;
    final goals = {
      for (final e in state.skillGoals.entries)
        e.key: SkillPractice.isPractice(e.value, done, state.equipment)
            ? (() {
                changed = true;
                return e.value.copyWith(practice: [...e.value.practice, now]);
              })()
            : e.value,
    };
    if (changed) await _save(state.copyWith(skillGoals: goals));
  }

  /// Средний уровень: попробовать периодизацию опытных (волна недель).
  Future<void> setRhythmTrial(bool on) =>
      _save(state.copyWith(rhythmTrial: on));

  /// Вид ближайшей тренировки вместо ритма — только на неё.
  Future<void> overrideVariant(WorkoutVariant v) => _save(
    state.copyWith(variantOverride: v, overrideAt: state.completedWorkouts),
  );

  /// Только для разработки: сразу перейти в фазу «База» или вернуться в «Старт».
  Future<void> debugTogglePhase() => _save(
    state.copyWith(
      completedWorkouts: state.phase == ProgramPhase.start
          ? ProgramPhase.startWorkouts
          : 0,
    ),
  );

  /// Самочувствие после тренировки (TRAINING_SYSTEM.md, раздел 6).
  Future<WellbeingResponse> recordWellbeing(
    Feeling feeling, {
    PainZone? zone,
    PainKind? kind,
  }) async {
    final now = DateTime.now();
    switch (feeling) {
      case Feeling.easy:
        final easy = state.easyInARow + 1;
        final boost = easy >= Wellbeing.easyInARowToBoost;
        await _save(
          state.copyWith(
            hardInARow: 0,
            easyInARow: boost ? 0 : easy,
            boostNext: boost || state.boostNext,
          ),
        );
        return WellbeingResponse(
          feeling: Feeling.easy,
          boostNext: boost,
          plan: boost ? planForHero(state, ref.read(heroProvider)) : null,
        );
      case Feeling.ok:
        await _save(state.copyWith(hardInARow: 0, easyInARow: 0));
        return const WellbeingResponse(feeling: Feeling.ok);
      case Feeling.hard:
        final hard = state.hardInARow + 1;
        final ease = hard >= Wellbeing.hardInARowToEase;
        await _save(
          state.copyWith(
            hardInARow: ease ? 0 : hard,
            easyInARow: 0,
            easeNext: ease || state.easeNext,
            boostNext: false,
          ),
        );
        return WellbeingResponse(
          feeling: Feeling.hard,
          easeNext: ease,
          plan: ease ? planForHero(state, ref.read(heroProvider)) : null,
        );
      case Feeling.pain when kind?.normal ?? false:
        // Мышцы забиты — нормальная усталость: зону не бережём, план не меняем.
        return WellbeingResponse(
          feeling: Feeling.pain,
          zone: zone ?? PainZone.other,
          kind: kind,
        );
      case Feeling.pain:
        final where = zone ?? PainZone.other;
        final repeated = state.painReports.any(
          (r) =>
              r.zone == where && now.difference(r.at) < Wellbeing.repeatWindow,
        );
        await _save(
          state.copyWith(
            painReports: [
              for (final r in state.painReports)
                if (now.difference(r.at) < Wellbeing.repeatWindow) r,
              PainReport(where, now),
            ],
          ),
        );
        return WellbeingResponse(
          feeling: Feeling.pain,
          zone: where,
          kind: kind,
          repeatedPain: repeated,
          plan: planForHero(state, ref.read(heroProvider)),
        );
    }
  }

  /// «Не зашло»: месяц ставим вместо него похожее (или возвращаем обратно).
  Future<void> toggleDislike(String exerciseId) {
    final disliked = {...state.disliked};
    disliked.containsKey(exerciseId)
        ? disliked.remove(exerciseId)
        : disliked[exerciseId] = DateTime.now();
    return _save(state.copyWith(disliked: disliked));
  }

  Future<void> _save(UserProgram program) async {
    state = program;
    await ref
        .read(prefsProvider)
        .setString(_programKey, jsonEncode(program.toJson()));
  }
}

final programProvider = NotifierProvider<ProgramNotifier, UserProgram>(
  ProgramNotifier.new,
);

/// План следующей тренировки с учётом героя: формат тренировок и отстающая часть.
AdaptedDay planForHero(UserProgram program, HeroProfile? hero) =>
    program.planFor(
      now: DateTime.now(),
      sessionsPerWeek: hero?.loadDays.length ?? 3,
      lagging: hero?.lagging.firstOrNull,
      level: trainingLevelOf(hero, program),
      format: hero?.format ?? TrainingFormat.custom,
      adjacent: hasAdjacentDays(hero?.loadDays ?? const []),
      weekdays: hero?.loadDays,
      goal: hero?.goal,
      // Подбор упражнений — по полу аватара (метка `f` в базе упражнений).
      female: hero?.look.sex == AvatarSex.female,
    );

/// Уровень по входной тренировке (п. 116), а без неё — по анкете героя.
TrainingLevel declaredLevelOf(HeroProfile? hero) =>
    TrainingLevel.values.asNameMap()[hero?.body.entryLevel] ??
    declaredLevel(
      experience: hero?.body.experience?.index ?? 0,
      pushUps: hero?.body.pushUps,
      pullUps: hero?.body.pullUps,
    );

/// Уровень подготовки: по анкете или по делу — что выше.
TrainingLevel trainingLevelOf(HeroProfile? hero, UserProgram program) {
  final declared = declaredLevelOf(hero);
  final proven = provenLevel(
    completedWorkouts: program.completedWorkouts,
    stepOf: (p) => program.levelOf(p, start: declared.startStep),
  );
  return proven.index > declared.index ? proven : declared;
}

/// Стартовая ступень лесенки — по уровню из анкеты.
int startLevelOf(HeroProfile? hero) => declaredLevelOf(hero).startStep;

final todayPlanProvider = Provider<AdaptedDay>(
  (ref) => planForHero(ref.watch(programProvider), ref.watch(heroProvider)),
);

class LastPlanResultNotifier extends Notifier<PlanResult?> {
  @override
  PlanResult? build() => null;

  void show(PlanResult? result) => state = result;
}

final lastPlanResultProvider =
    NotifierProvider<LastPlanResultNotifier, PlanResult?>(
      LastPlanResultNotifier.new,
    );
