import 'program.dart';
import 'session_builder.dart';

/// Неделя волновой периодизации (п. 154): средняя → тяжёлая → лёгкая по кругу.
///
/// Почему так: в метаанализах периодизированные программы дают больше силы,
/// чем однообразные (Rhea, Alderman 2004; Williams et al. 2017), а волнообразная
/// (недельная) смена нагрузки не уступает линейной и проще переносится
/// (Rhea et al. 2002; Harries et al. 2015). Лёгкая неделя раз в три — снять
/// накопленную усталость, не теряя навыка (Bell et al. 2023, разгрузка ≈ 1 нед.
/// каждые 4–8 нед. — у нас чаще, но мягче: объём −40 %, а не −50…70 %).
///
/// Имена 'regular' / 'strength' / 'deload' — от прежнего ритма, сохранены ради
/// старых данных на телефонах.
enum WorkoutVariant {
  regular(
    'Средняя неделя',
    'Обычный объём и вес: рост мышц и силы, 2 повтора в запасе',
  ),
  strength(
    'Тяжёлая неделя',
    'Вес на 5 % больше в базовых, на 2 повтора меньше, 1 в запасе — пик нагрузки',
  ),
  deload(
    'Лёгкая неделя',
    'Те же упражнения, подходов на 40 % меньше, вес ×0,85 — восстановиться перед новой волной',
  );

  const WorkoutVariant(this.label, this.description);

  final String label;
  final String description;
}

/// Периодизация опытных. Опытным — всегда, средним — по желанию («на пробу»),
/// новичкам — только средние недели: им пока важнее освоить технику и объём.
///
/// Неделя считается по сделанным тренировкам, а не по календарю: пропущенная
/// неделя не сдвигает лёгкую раньше времени.
class Periodization {
  const Periodization._();

  static bool available(TrainingLevel level, {required bool trial}) =>
      level == TrainingLevel.advanced ||
      (level == TrainingLevel.intermediate && trial);

  /// Порядок недель волны.
  static const wave = [
    WorkoutVariant.regular,
    WorkoutVariant.strength,
    WorkoutVariant.deload,
  ];

  /// Какая неделя (и тренировка) идёт по волне.
  static WorkoutVariant planned({
    required TrainingLevel level,
    required bool trial,
    required int completedWorkouts,
    required int sessionsPerWeek,
  }) {
    if (!available(level, trial: trial)) return WorkoutVariant.regular;
    final per = sessionsPerWeek.clamp(2, 6);
    return wave[(completedWorkouts ~/ per) % wave.length];
  }

  /// Тренировок до ближайшей лёгкой недели (0 — она уже идёт).
  static int untilDeload({
    required TrainingLevel level,
    required int completedWorkouts,
    required int sessionsPerWeek,
  }) {
    final per = sessionsPerWeek.clamp(2, 6);
    final cycle = per * wave.length;
    final pos = completedWorkouts % cycle;
    final lightFrom = per * wave.indexOf(WorkoutVariant.deload);
    return pos >= lightFrom ? 0 : lightFrom - pos;
  }

  /// Не базовые, хоть и в «тяге»: в тяжёлую неделю их не утяжеляем.
  static const _isolationHinges = {
    'leg_curl',
    'back_extension',
    'glute_bridge',
  };
  static const _compoundPatterns = {
    'squat',
    'hinge',
    'lunge',
    'push_h',
    'push_v',
    'pull_h',
    'pull_v',
  };

  static bool isCompound(PlannedExercise p) =>
      _compoundPatterns.contains(p.exercise.pattern) &&
      !_isolationHinges.contains(p.exerciseId);

  /// День под неделю волны. Рабочий вес двигается только в средние недели
  /// (weightFactor = 1): тяжёлая и лёгкая — производные от него.
  static ProgramDay apply(
    ProgramDay day,
    WorkoutVariant variant,
    TrainingLevel level,
  ) => switch (variant) {
    WorkoutVariant.regular => day,
    WorkoutVariant.strength => _heavy(day, level),
    WorkoutVariant.deload => ProgramDay(day.id, day.title, [
      for (final e in day.exercises)
        e.copyWith(
          sets: (e.sets * 0.6).ceil().clamp(1, 3),
          repsInReserve: 3,
          weightFactor: e.exercise.usesWeight ? 0.85 : 1,
        ),
    ]),
  };

  /// Тяжёлая: те же упражнения и подходы; базовые с весом — ×1,05, диапазон на
  /// 2 повтора ниже (не меньше 3), запас 1 (средним 2); остальное — запас на 1 меньше.
  static ProgramDay _heavy(ProgramDay day, TrainingLevel level) {
    final minReserve = level == TrainingLevel.advanced ? 1 : 2;
    return ProgramDay(day.id, day.title, [
      for (final e in day.exercises)
        if (e.exercise.usesWeight && isCompound(e))
          e.copyWith(
            repsMin: (e.repsMin - 2).clamp(3, 30),
            repsMax: (e.repsMax - 2).clamp(4, 30),
            repsInReserve: minReserve,
            weightFactor: 1.05,
          )
        else
          e.copyWith(repsInReserve: (e.repsInReserve - 1).clamp(minReserve, 5)),
    ]);
  }
}
