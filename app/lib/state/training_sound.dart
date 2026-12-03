import 'package:flutter/services.dart';

const _sound = MethodChannel('ironrise/sound');

/// Короткие сигналы тренировки (п. 72): старт упражнения и начало отдыха.
/// Звук — через поток уведомлений Android (учитывает громкость и беззвучный
/// режим), плюс короткая вибрация. Ошибки не мешают тренировке.
abstract final class TrainingSound {
  static Future<void> start() => _play('start', HapticFeedback.heavyImpact);

  static Future<void> rest() => _play('rest', HapticFeedback.lightImpact);

  /// Осталось 15 секунд.
  static Future<void> warn() => _play('warn', HapticFeedback.mediumImpact);

  /// Тик последних секунд (5…1).
  static Future<void> tick() => _play('tick', HapticFeedback.selectionClick);

  /// Время вышло: длинный ровный тон.
  static Future<void> end() => _play('end', HapticFeedback.heavyImpact);

  static Future<void> _play(
    String method,
    Future<void> Function() haptic,
  ) async {
    try {
      await haptic();
      await _sound.invokeMethod<bool>(method);
    } catch (_) {
      // Нет канала (тесты, не Android) — молча.
    }
  }
}

/// Сигналы отсчёта (п. 154): за 15 с до конца — короткий сигнал, с 5 до 1 —
/// тики, на нуле — длинный тон. Каждый — один раз, даже если таймер тикает
/// чаще секунды или пропустил её (приложение было в фоне — старые не догоняем).
class CountdownCues {
  CountdownCues({this.warnAt = 15, this.ticksFrom = 5, this.endTone = true});

  final int warnAt;
  final int ticksFrom;

  /// Длинный тон на нуле (иначе на нуле звучит свой сигнал экрана).
  final bool endTone;

  int? _last;

  /// Новый отсчёт (следующий шаг).
  void reset() => _last = null;

  /// [secondsLeft] — сколько целых секунд осталось (с округлением вверх).
  /// Возвращает, какой сигнал прозвучал (для тестов).
  String? update(int secondsLeft, {bool play = true}) {
    final last = _last;
    _last = secondsLeft;
    if (last == null || secondsLeft >= last) return null;
    String? cue;
    if (secondsLeft <= 0) {
      cue = endTone ? 'end' : null;
    } else if (secondsLeft <= ticksFrom) {
      cue = 'tick';
    } else if (secondsLeft == warnAt || (last > warnAt && secondsLeft < warnAt)) {
      cue = 'warn';
    }
    if (play) {
      switch (cue) {
        case 'end':
          TrainingSound.end();
        case 'tick':
          TrainingSound.tick();
        case 'warn':
          TrainingSound.warn();
      }
    }
    return cue;
  }
}
