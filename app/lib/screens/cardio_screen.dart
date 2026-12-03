import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../game/body_part.dart';
import '../game/cardio.dart';
import '../game/game_config.dart';
import '../state/cardio_norms.dart';
import '../state/cardio_state.dart';
import '../state/heart_rate_state.dart';
import '../state/providers.dart';
import '../state/training_log.dart';
import '../theme.dart';
import '../widgets/info_bubble.dart';
import '../widgets/fit_screen.dart';
import '../widgets/format.dart';
import '../widgets/delayed_confirm.dart';

/// Кардио: таймер и живой пульс. Опыт идёт в часть тела «Кардио».
class CardioScreen extends ConsumerWidget {
  const CardioScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(cardioProvider);
    return session == null
        ? const _ChooseActivity()
        : _ActiveCardio(session: session);
  }
}

class _ChooseActivity extends ConsumerStatefulWidget {
  const _ChooseActivity();

  @override
  ConsumerState<_ChooseActivity> createState() => _ChooseActivityState();
}

class _ChooseActivityState extends ConsumerState<_ChooseActivity> {
  /// Вид кардио не выбран заранее: человек сам отмечает, чем занимается, —
  /// иначе «бег» по умолчанию записывался вместо велосипеда или скакалки.
  CardioActivity? _activity;

  @override
  Widget build(BuildContext context) {
    final pulse = ref.watch(heartRateProvider);
    final zone = _zoneFor(ref, _activity);
    final norm = _activity == null
        ? null
        : cardioNormOf(ref.watch(cardioNormsProvider).value, _activity!);
    final calibration = ref
        .watch(cardioNormsProvider)
        .value
        ?.calibrationSessions;
    final done = doneToday(
      ref.watch(trainingLogProvider),
      WorkoutKind.cardio,
      DateTime.now(),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Кардио')),
      body: SafeArea(
        top: false,
        // Маленький экран или крупный шрифт — прокрутка вместо наложения.
        child: FitScreen(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Чем занимаешься?',
                  style: TextStyle(
                    fontSize: 15,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in CardioActivity.values)
                      if (a != CardioActivity.recovery)
                        ChoiceChip(
                          label: Text(a.label),
                          selected: a == _activity,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _activity = a),
                        ),
                  ],
                ),
                const Spacer(),
                Icon(
                  LucideIcons.heartPulse,
                  size: 40,
                  color: BodyPart.cardio.color,
                ),
                const SizedBox(height: 12),
                Text(
                  switch (norm) {
                    // Первые сессии вида — узнаём свой обычный пульс на нём.
                    final n? when n.calibrating =>
                      'Калибровка «${_activity!.label}»: тренировка '
                          '${n.sessions + 1} из ${calibration ?? 2}. Засчитываются '
                          'минуты от $zone уд/мин — так узнаем твой обычный пульс, '
                          'и норма станет своей',
                    final _? =>
                      'Твоя норма для «${_activity!.label}» — от $zone уд/мин: '
                          'по твоим прошлым тренировкам. '
                          'Без датчика засчитывается половина времени',
                    null =>
                      'Опыт идёт за минуты с пульсом от $zone уд/мин (зона 2). '
                          'Без датчика засчитывается половина времени',
                  },
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
                if (!pulse.isConnected) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => context.push('/profile/heart-rate'),
                    icon: const Icon(LucideIcons.bluetooth, size: 16),
                    label: const Text('Подключить датчик пульса'),
                  ),
                ],
                const Spacer(),
                if (done)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Кардио сегодня уже было: одно в день. Завтра — снова',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: done || _activity == null
                      ? null
                      : () =>
                            ref.read(cardioProvider.notifier).start(_activity!),
                  child: Text(
                    _activity == null && !done ? 'Выбери вид кардио' : 'Старт',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveCardio extends ConsumerStatefulWidget {
  const _ActiveCardio({required this.session});

  final CardioSession session;

  @override
  ConsumerState<_ActiveCardio> createState() => _ActiveCardioState();
}

class _ActiveCardioState extends ConsumerState<_ActiveCardio> {
  late final Timer _ticker;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  Future<void> _finish() async {
    final sure = await confirmWithDelay(
      context,
      title: 'Завершить кардио?',
      message: 'Продолжить эту сессию после завершения нельзя',
      confirm: 'Завершить',
    );
    if (!sure || !mounted) return;
    setState(() => _finishing = true);
    final summary = await ref.read(cardioProvider.notifier).finish();
    if (!mounted) return;
    if (summary != null) context.go('/workout/result');
  }

  Future<void> _confirmCancel() async {
    // Ссылку берём до диалога: экран могут закрыть, пока он открыт (п. 137).
    final cardio = ref.read(cardioProvider.notifier);
    final cancel = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Отменить кардио'),
        content: const Text('Время не сохранится'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Продолжить'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Отменить'),
          ),
        ],
      ),
    );
    if (cancel == true) cardio.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final now = DateTime.now();
    final elapsed = now.difference(session.startedAt);
    final pulse = ref.watch(heartRateProvider);
    final zone = _zoneFor(ref, session.activity);
    final samples = ref
        .read(heartRateProvider.notifier)
        .samplesBetween(session.startedAt, now);
    final inZone = CardioScoring.timeInZone(samples, zone);
    final bpm = pulse.bpm;
    final accent = Theme.of(context).colorScheme.primary;

    final (zoneText, zoneColor) = switch (bpm) {
      null => (
        'Нет пульса — засчитается половина времени',
        AppColors.textMuted,
      ),
      final b when b >= zone => ('В зоне, так держать', accent),
      _ => ('Ниже зоны: добавь темп до $zone', AppColors.textSecondary),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(session.activity.label),
        actions: [
          IconButton(
            tooltip: 'Отменить кардио',
            onPressed: _confirmCancel,
            icon: const Icon(
              LucideIcons.x,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        // Маленький экран или крупный шрифт — прокрутка вместо наложения.
        child: FitScreen(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                // Подсказки по нажатию на каждый элемент (п. 127).
                Builder(
                  builder: (c) => GestureDetector(
                    onTap: () => showInfoBubble(
                      c,
                      title: 'Время кардио',
                      text:
                          'Сколько идёт тренировка. Опыт — за минуты: с пульсом в '
                          'зоне — полностью, ниже зоны или без пульса — наполовину. '
                          'Больше ${GameConfig.cardioMaxMinutes} минут не засчитывается.',
                    ),
                    child: Text(
                      formatClock(elapsed),
                      textAlign: TextAlign.center,
                      style: figureStyle(size: 64),
                    ),
                  ),
                ),
                if (elapsed.inMinutes >= GameConfig.cardioMaxMinutes)
                  const Text(
                    'Больше 2 часов не засчитывается',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                  ),
                const SizedBox(height: 32),
                Row(
                  children: [
                    Expanded(
                      child: _Stat(
                        icon: LucideIcons.heart,
                        iconColor: bpm == null
                            ? AppColors.textMuted
                            : BodyPart.cardio.color,
                        value: bpm?.toString() ?? '—',
                        label: 'уд/мин',
                        infoTitle: 'Пульс сейчас',
                        info: bpm == null
                            ? 'Живого пульса нет: часы или датчик не подключены. Если '
                                  'часы пишут пульс в Samsung Health или Health Connect, '
                                  'он придёт после тренировки и засчитается в итоге.'
                            : 'Пульс с часов или датчика. По нему считаются минуты в '
                                  'зоне и проверяется, что тренировка была.',
                      ),
                    ),
                    Expanded(
                      child: _Stat(
                        icon: LucideIcons.target,
                        iconColor: accent,
                        // Без живого пульса считать нечего — не «0», а прочерк.
                        value: samples.isEmpty ? '—' : '${inZone.inMinutes}',
                        label: 'мин при пульсе от $zone',
                        infoTitle: 'Минуты в зоне',
                        info:
                            'Сколько минут пульс был не ниже $zone уд/мин — это нижняя '
                            'граница зоны 2 (или твоя личная норма этого вида кардио). '
                            'Эти минуты дают полный опыт, остальные — половину. '
                            'Ходьба часто ниже зоны — прибавь темп или подъём. '
                            'Пульс из Samsung Health приходит после тренировки: тогда '
                            'здесь прочерк, а минуты посчитаются в итоге.',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Builder(
                  builder: (c) => GestureDetector(
                    onTap: () => showInfoBubble(
                      c,
                      title: 'Зона пульса',
                      text:
                          'Зона 2 — спокойный, но рабочий темп: можно говорить '
                          'короткими фразами. Порог $zone уд/мин считается по '
                          'возрасту и пульсу покоя из профиля, а после нескольких '
                          'тренировок — по твоей личной норме.',
                    ),
                    child: Text(
                      zoneText,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: zoneColor),
                    ),
                  ),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: _finishing ? null : _finish,
                  child: const Text('Завершить'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    required this.infoTitle,
    required this.info,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final String infoTitle;
  final String info;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$value $label',
    button: true,
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showInfoBubble(context, title: infoTitle, text: info),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(height: 6),
            Text(value, style: figureStyle(size: 32)),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    ),
  );
}

/// С какого пульса минуты идут полностью: своя норма вида (с сервера), иначе
/// нижняя граница зоны 2 с учётом возраста и пульса покоя из профиля.
int _zoneFor(WidgetRef ref, [CardioActivity? activity]) {
  if (activity != null) {
    final norm = cardioNormOf(ref.watch(cardioNormsProvider).value, activity);
    if (norm != null) return norm.bound;
  }
  final hero = ref.watch(heroProvider);
  return hero == null
      ? CardioScoring.zoneLowerBound()
      : CardioScoring.zoneLowerBound(
          resting: hero.restingHeartRate,
          max: hero.maxHeartRate,
        );
}
