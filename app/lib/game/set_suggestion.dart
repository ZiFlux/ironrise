/// Следующий подход по ходу упражнения (п. 154): вес и повторы подстраиваются под
/// то, как прошёл предыдущий, — без «космических» скачков.
///
/// - первый подход — рабочий вес программы и верх диапазона;
/// - сделал на 3+ повтора больше верха — на один шаг тяжелее (не больше +10 %);
/// - попал в диапазон — тот же вес, цель — столько же, но не меньше низа;
/// - не добрал до низа на 1–2 повтора — на шаг легче;
/// - не добрал сильно — по формуле Эпли к верху диапазона, не больше −15 % за раз;
/// - два подхода подряд сильно ниже диапазона — подходов хватит (лучше меньше,
///   чем через силу и с плохой техникой).
library;

import 'program.dart';
import 'workout.dart';

enum SetHint { start, same, heavier, lighter, enough }

typedef SetSuggestion = ({double weight, int reps, SetHint hint});

/// До 0,5 кг — такие шаги есть у блинов и гантелей.
double _round(double kg) => (kg * 2).round() / 2;

SetSuggestion suggestNextSet({
  required PlannedExercise plan,
  required ExerciseProgress progress,
  required List<SetRecord> done,
}) {
  final exercise = plan.exercise;
  final range = DoubleProgression.repsRange(plan, progress);
  if (done.isEmpty) {
    return (
      weight: exercise.usesWeight ? plan.suggestedWeight(progress) : 0,
      reps: range.max,
      hint: SetHint.start,
    );
  }
  final last = done.last;
  final missedBadly = [
    for (final s in done.reversed.take(2)) s.reps < range.min - 2,
  ];
  if (missedBadly.length == 2 && missedBadly.every((m) => m)) {
    return (weight: last.weight, reps: last.reps, hint: SetHint.enough);
  }
  if (!exercise.usesWeight || last.weight <= 0) {
    // Без веса двигаем только повторы.
    final reps = last.reps.clamp(range.min, range.max + 2);
    return (
      weight: 0,
      reps: reps,
      hint: last.reps < range.min ? SetHint.lighter : SetHint.same,
    );
  }
  final step = DoubleProgression.weightStep(exercise, last.weight);
  final w = last.weight;
  if (last.reps >= range.max + 3) {
    final cap = w * 1.1 > w + 0.5 ? w * 1.1 : w + 0.5;
    final up = _round(w + step < cap ? w + step : cap);
    return (weight: up, reps: range.max, hint: SetHint.heavier);
  }
  if (last.reps >= range.min) {
    return (
      weight: w,
      reps: last.reps.clamp(range.min, range.max),
      hint: SetHint.same,
    );
  }
  if (last.reps >= range.min - 2) {
    return (
      weight: _round(w - step < 0 ? 0 : w - step),
      reps: range.min,
      hint: SetHint.lighter,
    );
  }
  // Сильный недобор: вес под верх диапазона по Эпли, но не легче 85 %.
  final oneRm = w * (1 + last.reps / 30);
  final byEpley = oneRm / (1 + range.max / 30);
  final down = _round(byEpley < w * 0.85 ? w * 0.85 : byEpley);
  return (
    weight: down < w ? down : _round(w - step < 0 ? 0 : w - step),
    reps: range.min,
    hint: SetHint.lighter,
  );
}

/// Короткое пояснение под полями ввода.
String setHintText(SetHint hint) => switch (hint) {
  SetHint.start => 'Предлагаем рабочий вес программы',
  SetHint.same => 'Вес тот же — держи технику',
  SetHint.heavier => 'Было легко — чуть тяжелее',
  SetHint.lighter => 'Тяжеловато — чуть легче, чтобы попасть в диапазон',
  SetHint.enough =>
    'Два подхода подряд сильно ниже цели — на сегодня хватит. '
        'В следующий раз вес будет меньше',
};
