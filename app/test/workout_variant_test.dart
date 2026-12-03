import 'package:flutter_test/flutter_test.dart';
import 'package:ironrise/game/program.dart';
import 'package:ironrise/game/session_builder.dart';
import 'package:ironrise/game/workout.dart';
import 'package:ironrise/game/workout_variant.dart';

void main() {
  List<WorkoutVariant> rhythm(TrainingLevel level, {bool trial = false}) => [
    for (var i = 0; i < 24; i++)
      Periodization.planned(
        level: level,
        trial: trial,
        completedWorkouts: i,
        sessionsPerWeek: 4,
      ),
  ];

  int total(ProgramDay d) => d.exercises.fold(0, (a, e) => a + e.sets);

  test('новичку — только средние недели, среднему — по желанию', () {
    expect(rhythm(TrainingLevel.novice).toSet(), {WorkoutVariant.regular});
    expect(rhythm(TrainingLevel.intermediate).toSet(), {
      WorkoutVariant.regular,
    });
    expect(
      rhythm(TrainingLevel.intermediate, trial: true),
      contains(WorkoutVariant.deload),
    );
  });

  test('опытный: недели волной — средняя, тяжёлая, лёгкая, снова средняя', () {
    final r = rhythm(TrainingLevel.advanced);
    expect(r.sublist(0, 4).toSet(), {WorkoutVariant.regular});
    expect(r.sublist(4, 8).toSet(), {WorkoutVariant.strength});
    expect(r.sublist(8, 12).toSet(), {WorkoutVariant.deload});
    expect(r[12], WorkoutVariant.regular);
    expect(
      Periodization.untilDeload(
        level: TrainingLevel.advanced,
        completedWorkouts: 5,
        sessionsPerWeek: 4,
      ),
      3,
    );
    expect(
      Periodization.untilDeload(
        level: TrainingLevel.advanced,
        completedWorkouts: 9,
        sessionsPerWeek: 4,
      ),
      0,
    );
  });

  final day = SessionBuilder.days(
    level: TrainingLevel.advanced,
    sessionsPerWeek: 4,
    equipment: Equipment.gym,
    stepOf: (_) => 3,
  ).first;

  test('тяжёлая: те же упражнения и подходы, базовые тяжелее и короче', () {
    final h = Periodization.apply(
      day,
      WorkoutVariant.strength,
      TrainingLevel.advanced,
    );
    expect(
      h.exercises.map((e) => e.exerciseId),
      day.exercises.map((e) => e.exerciseId),
    );
    expect(total(h), total(day));
    final i = day.exercises.indexWhere(
      (e) => e.exercise.usesWeight && Periodization.isCompound(e),
    );
    expect(h.exercises[i].weightFactor, 1.05);
    expect(h.exercises[i].repsMax, day.exercises[i].repsMax - 2);
    expect(h.exercises[i].repsInReserve, 1);
  });

  test('лёгкая: те же упражнения, подходов меньше, вес ×0,85', () {
    final d = Periodization.apply(
      day,
      WorkoutVariant.deload,
      TrainingLevel.advanced,
    );
    expect(
      d.exercises.map((e) => e.exerciseId),
      day.exercises.map((e) => e.exerciseId),
    );
    expect(total(d), lessThan(total(day)));
    expect(d.exercises.every((e) => e.repsInReserve == 3), isTrue);
    const progress = ExerciseProgress(workingWeight: 100);
    expect(
      d.exercises
          .firstWhere((e) => e.exercise.usesWeight)
          .suggestedWeight(progress),
      85,
    );
  });
}
