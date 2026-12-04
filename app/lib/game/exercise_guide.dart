import 'exercise_data.dart';

/// Техника выполнения (shared/technique/ru.json): исходное положение — хват,
/// стойка, настройка тренажёра; шаги; дыхание; возможные ошибки.
class ExerciseGuide {
  const ExerciseGuide({
    this.setup = const [],
    required this.steps,
    this.breathing,
    required this.mistakes,
  });

  final List<String> setup;
  final List<String> steps;
  final String? breathing;
  final List<String> mistakes;

  /// Главная ошибка — первая в списке (короткие подсказки).
  String get mistake => mistakes.first;
}

/// Техника силовых и разминочных упражнений (shared/exercises.json).
const exerciseGuides = generatedGuides;
