import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme.dart';

/// Сколько секунд нельзя нажать «Принимаю»: успеть прочитать (п. 159).
const honestPlaySeconds = 10;

const honestPlayTitle = 'Честная игра';

/// Абзацы окна. Смысл: приложение работает при добросовестном использовании,
/// за результат при ложных данных не отвечаем, врача и тренера не заменяем.
const honestPlayParagraphs = [
  'IronRise подбирает уровень, веса и нагрузку по тому, что ты в него '
      'вносишь: подходам, повторам, весам, пульсу и самочувствию.',
  'План работает, когда данные честные. Отмеченные, но не сделанные подходы, '
      'завышенные веса, тренировка «для галочки» — и программа строится на '
      'неверных цифрах: прогресс пойдёт медленнее или не туда. За такой '
      'результат мы ответственности не несём.',
  'Приложение не заменяет врача и тренера. Боль, головокружение, плохое '
      'самочувствие — остановись и обратись к специалисту.',
  'Тренируйся честно — и сильнее станет не только герой.',
];

/// Окно «Честная игра» для новых игроков. true — принял.
Future<bool> showHonestPlayDialog(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const HonestPlayDialog(),
    ) ??
    false;

class HonestPlayDialog extends StatefulWidget {
  const HonestPlayDialog({super.key});

  @override
  State<HonestPlayDialog> createState() => _HonestPlayDialogState();
}

class _HonestPlayDialogState extends State<HonestPlayDialog> {
  int _left = honestPlaySeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _left--);
      if (_left <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.surface,
    icon: Icon(
      LucideIcons.handshake,
      color: Theme.of(context).colorScheme.primary,
    ),
    title: const Text(honestPlayTitle),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, p) in honestPlayParagraphs.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                p,
                style: TextStyle(
                  fontSize: 14,
                  color: i == honestPlayParagraphs.length - 1
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                  fontWeight: i == honestPlayParagraphs.length - 1
                      ? FontWeight.w500
                      : FontWeight.w400,
                ),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Назад'),
      ),
      FilledButton(
        onPressed: _left > 0 ? null : () => Navigator.pop(context, true),
        child: Text(_left > 0 ? 'Принимаю ($_left)' : 'Принимаю'),
      ),
    ],
  );
}
