import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../game/exercise_guide.dart';
import '../theme.dart';

/// Техника упражнения по разделам (п. 163): исходное положение (хват, стойка,
/// настройка тренажёра), выполнение по шагам, дыхание и возможные ошибки.
class TechniqueView extends StatelessWidget {
  const TechniqueView(this.guide, {super.key});

  final ExerciseGuide guide;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (guide.setup.isNotEmpty) ...[
        const TechniqueHeading('Исходное положение'),
        for (final s in guide.setup) _Bullet(s),
      ],
      const TechniqueHeading('Выполнение'),
      for (final (i, step) in guide.steps.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Text('${i + 1}', style: figureStyle(size: 14)),
              ),
              Expanded(child: Text(step, style: const TextStyle(fontSize: 14))),
            ],
          ),
        ),
      if (guide.breathing case final b? when b.isNotEmpty) ...[
        const TechniqueHeading('Дыхание'),
        _Bullet(b, icon: LucideIcons.wind),
      ],
      TechniqueMistakes(guide.mistakes),
    ],
  );
}

/// «Возможные ошибки»: списком, спокойным цветом — это подсказка, а не тревога.
class TechniqueMistakes extends StatelessWidget {
  const TechniqueMistakes(this.mistakes, {super.key});

  final List<String> mistakes;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const TechniqueHeading('Возможные ошибки'),
      for (final m in mistakes)
        _Bullet(m, icon: LucideIcons.circleX, color: const Color(0xFFFFB547)),
    ],
  );
}

class TechniqueHeading extends StatelessWidget {
  const TechniqueHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
    ),
  );
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text, {this.icon, this.color});

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: icon == null
                ? const Text('•', style: TextStyle(color: AppColors.textMuted))
                : Icon(icon, size: 14, color: color ?? AppColors.textMuted),
          ),
        ),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}
