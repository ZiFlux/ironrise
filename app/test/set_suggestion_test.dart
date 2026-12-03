import 'package:flutter_test/flutter_test.dart';
import 'package:ironrise/game/program.dart';
import 'package:ironrise/game/set_suggestion.dart';
import 'package:ironrise/game/workout.dart';

const _bench = PlannedExercise(
  'bench_press',
  sets: 3,
  repsMin: 8,
  repsMax: 10,
  repsInReserve: 2,
);
const _progress = ExerciseProgress(workingWeight: 60);

SetSuggestion _after(List<(double, int)> sets) => suggestNextSet(
  plan: _bench,
  progress: _progress,
  done: [for (final (w, r) in sets) SetRecord(weight: w, reps: r)],
);

void main() {
  test('первый подход — рабочий вес и верх диапазона', () {
    final s = _after([]);
    expect((s.weight, s.reps, s.hint), (60.0, 10, SetHint.start));
  });

  test('в диапазоне — вес тот же', () {
    final s = _after([(60, 9)]);
    expect((s.weight, s.reps, s.hint), (60.0, 9, SetHint.same));
  });

  test('сильно больше верха — один шаг вверх, не больше +10 %', () {
    final s = _after([(60, 14)]);
    expect((s.weight, s.hint), (62.5, SetHint.heavier));
    final light = _after([(10, 20)]);
    expect(light.weight, 11, reason: '+2,5 к 10 кг — это +25 %, режем до +10 %');
  });

  test('чуть не добрал — шаг вниз', () {
    final s = _after([(60, 7)]);
    expect((s.weight, s.reps, s.hint), (57.5, 8, SetHint.lighter));
  });

  test('сильно не добрал — по Эпли, но не легче 85 %', () {
    final s = _after([(60, 3)]);
    expect(s.weight, greaterThanOrEqualTo(51));
    expect(s.weight, lessThan(60));
    expect(s.weight * 2 % 1, 0, reason: 'шаг 0,5 кг');
  });

  test('два сильных недобора подряд — подходов хватит', () {
    expect(_after([(60, 4), (55, 5)]).hint, SetHint.enough);
  });
}
