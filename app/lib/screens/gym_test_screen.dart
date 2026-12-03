import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../game/gym_assessment.dart';
import '../game/session_builder.dart' show TrainingLevel;
import '../state/entry_test_state.dart';
import '../state/providers.dart';
import '../state/training_sound.dart';
import '../theme.dart';
import '../widgets/format.dart';

/// Оценочная тренировка в зале (п. 158): 8 тренажёров, по одному рабочему
/// подходу. Итог — уровень по группам мышц, общий уровень и стартовые веса.
class GymTestScreen extends ConsumerStatefulWidget {
  const GymTestScreen({super.key});

  @override
  ConsumerState<GymTestScreen> createState() => _GymTestScreenState();
}

enum _Phase { intro, exercise, rest, done }

class _GymTestScreenState extends ConsumerState<GymTestScreen> {
  _Phase _phase = _Phase.intro;
  int _index = 0;
  final _sets = <GymTestItem, GymTestSet>{};
  final _weight = TextEditingController();
  final _reps = TextEditingController();
  final _body = TextEditingController();
  DateTime? _restEnd;
  Timer? _ticker;
  CountdownCues _cues = CountdownCues(endTone: false);
  GymTestResult? _result;
  bool _saving = false;

  /// Слишком лёгкий вес: предложили повторить тяжелее.
  bool _tooLight = false;

  GymTestItem get _item => GymTestItem.values[_index];

  @override
  void initState() {
    super.initState();
    final w = ref.read(heroProvider)?.body.weightKg;
    if (w != null) _body.text = _fmt(w);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _weight.dispose();
    _reps.dispose();
    _body.dispose();
    super.dispose();
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  double? get _bodyWeight {
    final v = double.tryParse(_body.text.replaceAll(',', '.'));
    return v == null || v < 30 || v > 250 ? null : v;
  }

  GymTestSet? get _input {
    final w = double.tryParse(_weight.text.replaceAll(',', '.'));
    final r = int.tryParse(_reps.text);
    if (w == null || w <= 0 || w > 500 || r == null || r < 1 || r > 50) {
      return null;
    }
    return (weight: w, reps: r);
  }

  void _record() {
    final set = _input;
    if (set == null) return;
    FocusScope.of(context).unfocus();
    // Больше 15 повторов — максимум по ним неточен: предложим потяжелее, но
    // результат всё равно запишем, если человек не хочет повторять.
    if (set.reps > gymTestRepsTooMany && !_tooLight) {
      setState(() => _tooLight = true);
      return;
    }
    _sets[_item] = set;
    _next();
  }

  void _skip() {
    _sets.remove(_item);
    _next();
  }

  void _next() {
    _weight.clear();
    _reps.clear();
    _tooLight = false;
    if (_index == GymTestItem.values.length - 1) {
      _finish();
      return;
    }
    TrainingSound.rest();
    setState(() {
      _phase = _Phase.rest;
      _restEnd = DateTime.now().add(gymTestRest);
    });
    _cues = CountdownCues(endTone: false);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final ms = _restEnd!.difference(DateTime.now()).inMilliseconds;
      _cues.update(ms <= 0 ? 0 : (ms + 999) ~/ 1000);
      if (ms <= 0) {
        _afterRest();
      } else {
        setState(() {});
      }
    });
  }

  void _afterRest() {
    _ticker?.cancel();
    TrainingSound.start();
    setState(() {
      _index++;
      _phase = _Phase.exercise;
    });
  }

  Future<void> _finish() async {
    _ticker?.cancel();
    final hero = ref.read(heroProvider);
    final result = GymTestResult(
      at: DateTime.now(),
      bodyWeight: _bodyWeight ?? defaultBodyWeight(hero?.body.sex),
      sets: Map.of(_sets),
    );
    setState(() => _saving = true);
    if (result.sets.isNotEmpty) {
      await ref.read(gymTestProvider.notifier).save(result);
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _result = result;
      _phase = _Phase.done;
    });
  }

  Future<void> _later() async {
    await ref.read(entryTestProvider.notifier).skip();
    if (mounted) context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Оценка в зале'),
        automaticallyImplyLeading: _phase == _Phase.intro,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: switch (_phase) {
            _Phase.intro => _intro(accent),
            _Phase.exercise => _exercise(accent),
            _Phase.rest => _rest(),
            _Phase.done => _done(accent),
          },
        ),
      ),
    );
  }

  Widget _intro(Color accent) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: ListView(
          children: [
            const Text(
              'Первая тренировка — оценка',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            const Text(
              'Восемь тренажёров, по одному на группу мышц, ~35 минут. В каждом — '
              'разминочный подход и один рабочий: вес, который поднимешь 6–12 раз, '
              'до 1–2 повторов в запасе. Это не тест на максимум — останавливайся, '
              'как только техника ломается. По результату определим уровень по '
              'каждой группе и подберём стартовые веса.',
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 16),
            for (final item in GymTestItem.values)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(LucideIcons.dumbbell, color: accent, size: 20),
                title: Text(item.group),
                subtitle: Text(item.exercise.name),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _body,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Твой вес',
                suffixText: 'кг',
                helperText: 'Сила считается относительно веса тела',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            const Text(
              'Нет тренажёра — пропусти его. Боль, головокружение, давит в груди — '
              'сразу остановись.',
              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
      FilledButton(
        onPressed: _bodyWeight == null
            ? null
            : () => setState(() => _phase = _Phase.exercise),
        child: const Text('Начать'),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: () => context.go('/entry-test'),
        style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
        child: const Text('Я не в зале — тест дома без инвентаря'),
      ),
      TextButton(
        onPressed: _later,
        style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
        child: const Text('Позже — план пока будет по анкете'),
      ),
    ],
  );

  Widget _exercise(Color accent) {
    final item = _item;
    final unit = item.perDumbbell ? 'кг (одна гантель)' : 'кг';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(value: _index / GymTestItem.values.length),
        const SizedBox(height: 16),
        Text(
          '${_index + 1} из ${GymTestItem.values.length} · ${item.group}',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(item.exercise.name, style: TextStyle(fontSize: 16, color: accent)),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            children: [
              Text(
                item.how,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                '1. Разминка: лёгкий вес, 10–12 повторов.\n'
                '2. Минута отдыха.\n'
                '3. Рабочий подход: вес на 6–12 раз, до 1–2 повторов в запасе.',
                style: TextStyle(fontSize: 14, height: 1.5),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _weight,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Вес',
                        suffixText: unit,
                      ),
                      onChanged: (_) => setState(() => _tooLight = false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _reps,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'Повторов'),
                      onChanged: (_) => setState(() => _tooLight = false),
                    ),
                  ),
                ],
              ),
              if (_tooLight) ...[
                const SizedBox(height: 12),
                const Text(
                  'Больше 15 повторов — вес лёгкий, оценка выйдет неточной. '
                  'Отдохни 2 минуты и повтори потяжелее или запиши как есть.',
                  style: TextStyle(fontSize: 13, color: Color(0xFFFFB547)),
                ),
              ],
            ],
          ),
        ),
        FilledButton(
          onPressed: _input == null ? null : _record,
          child: Text(_tooLight ? 'Записать как есть' : 'Записать подход'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _saving ? null : _skip,
          child: const Text('Нет тренажёра — пропустить'),
        ),
      ],
    );
  }

  Widget _rest() {
    final left = _restEnd!.difference(DateTime.now());
    final next = GymTestItem.values[_index + 1];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: (_index + 1) / GymTestItem.values.length,
        ),
        const SizedBox(height: 16),
        Text(
          'Отдых · дальше: ${next.group}',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          '${next.exercise.name}. Пока идёшь к тренажёру — настрой сиденье.',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const Spacer(),
        Center(
          child: Text(
            formatClock(left.isNegative ? Duration.zero : left),
            style: const TextStyle(
              fontSize: 72,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const Spacer(),
        OutlinedButton(
          onPressed: _afterRest,
          child: const Text('Пропустить отдых'),
        ),
      ],
    );
  }

  Widget _done(Color accent) {
    final r = _result!;
    final sex = ref.read(heroProvider)?.body.sex;
    final levels = r.levels(sex);
    final enough = r.sets.length >= 3;
    final weights = r.startWeights();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            children: [
              Icon(LucideIcons.trophy, size: 48, color: accent),
              const SizedBox(height: 12),
              Text(
                enough
                    ? 'Уровень: ${r.level(sex).label}'
                    : 'Мало данных для уровня',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                enough
                    ? 'Уровень — по большинству групп. Стартовые веса уже в плане: '
                          'на тренировке они подстроятся по подходам.'
                    : 'Нужно хотя бы три тренажёра. Веса для сделанных упражнений '
                          'всё равно сохранили.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              for (final item in GymTestItem.values)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.group),
                  subtitle: Text(
                    r.sets[item] == null
                        ? 'пропущено'
                        : '${_fmt(r.sets[item]!.weight)} кг × ${r.sets[item]!.reps} · '
                              'старт ${_fmt(weights[item.exerciseId] ?? 0)} кг',
                  ),
                  trailing: levels[item] == null
                      ? null
                      : _LevelChip(levels[item]!),
                ),
            ],
          ),
        ),
        FilledButton(
          onPressed: () => context.go('/'),
          child: const Text('Готово'),
        ),
      ],
    );
  }
}

class _LevelChip extends StatelessWidget {
  const _LevelChip(this.level);

  final TrainingLevel level;

  @override
  Widget build(BuildContext context) {
    final color = switch (level) {
      TrainingLevel.novice => AppColors.textSecondary,
      TrainingLevel.intermediate => Theme.of(context).colorScheme.primary,
      TrainingLevel.advanced => const Color(0xFFFFB547),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(level.label, style: TextStyle(fontSize: 12, color: color)),
    );
  }
}
