import 'package:flutter_test/flutter_test.dart';
import 'package:ironrise/game/exercise_catalog.dart';
import 'package:ironrise/game/gym_assessment.dart';
import 'package:ironrise/game/session_builder.dart';
import 'package:ironrise/state/hero.dart' show Sex;

void main() {
  test('все упражнения оценки и похожие есть в базе', () {
    for (final item in GymTestItem.values) {
      expect(ExerciseCatalog.tryById(item.exerciseId), isNotNull);
      expect(item.exercise.usesWeight, isTrue, reason: item.exerciseId);
      for (final (id, _) in gymRelated[item] ?? const <(String, double)>[]) {
        expect(ExerciseCatalog.tryById(id), isNotNull, reason: id);
      }
    }
  });

  test('максимум — Эпли с поправкой на запас', () {
    expect(gymOneRepMax((weight: 100, reps: 9)), closeTo(133.3, 0.1));
  });

  test('уровень группы — по доле веса тела', () {
    // 80 кг × 9 → ≈107 кг, 1,33 веса тела при 80 кг: жим ногами — новичок.
    expect(
      gymLevelOf(GymTestItem.legs, (weight: 80, reps: 9), 80, Sex.male),
      TrainingLevel.novice,
    );
    expect(
      gymLevelOf(GymTestItem.legs, (weight: 160, reps: 9), 80, Sex.male),
      TrainingLevel.advanced,
    );
    // У женщин пороги ниже: тот же результат — выше уровень.
    expect(
      gymLevelOf(GymTestItem.chest, (weight: 30, reps: 9), 60, Sex.female),
      TrainingLevel.intermediate,
    );
  });

  GymTestResult result(Map<GymTestItem, GymTestSet> sets) =>
      GymTestResult(at: DateTime(2026, 12, 3), bodyWeight: 80, sets: sets);

  test('общий уровень — по большинству, при равенстве ниже', () {
    final r = result({
      GymTestItem.legs: (weight: 160, reps: 9), // опытный
      GymTestItem.chest: (weight: 60, reps: 9), // средний
      GymTestItem.backVertical: (weight: 60, reps: 9), // средний
      GymTestItem.biceps: (weight: 10, reps: 9), // новичок
    });
    expect(r.level(Sex.male), TrainingLevel.intermediate);
    final tie = result({
      GymTestItem.legs: (weight: 160, reps: 9),
      GymTestItem.chest: (weight: 60, reps: 9),
      GymTestItem.biceps: (weight: 10, reps: 9),
    });
    expect(tie.level(Sex.male), TrainingLevel.novice);
    expect(
      result({GymTestItem.legs: (weight: 300, reps: 9)}).level(Sex.male),
      TrainingLevel.novice,
      reason: 'меньше трёх групп — не оцениваем',
    );
  });

  test('стартовые веса: ~70 % максимума вниз до шага, похожие — долей', () {
    final w = result({
      GymTestItem.chest: (weight: 60, reps: 9),
      GymTestItem.shoulders: (weight: 16, reps: 9),
    }).startWeights();
    // 60 × 1,333 × 0,7 = 56 → 55.
    expect(w['machine_chest_press'], 55);
    expect(w['bench_press'], 40); // 56 × 0,75 = 42 → 40
    // Гантели — шаг 1 кг: 16 × 1,333 × 0,7 = 14,9 → 14.
    expect(w['db_shoulder_press'], 14);
    expect(w['lateral_raise'], 4); // 14,9 × 0,3 = 4,48 → 4
  });

  test('JSON туда и обратно', () {
    final r = result({GymTestItem.legs: (weight: 100, reps: 10)});
    final back = GymTestResult.fromJson(r.toJson());
    expect(back.sets, r.sets);
    expect(back.bodyWeight, 80);
  });
}
