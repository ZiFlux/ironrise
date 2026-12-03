import 'package:flutter_test/flutter_test.dart';
import 'package:ironrise/state/training_sound.dart';

void main() {
  test('15 с — сигнал, 5…1 — тики, ноль — длинный тон; каждый раз один', () {
    final cues = CountdownCues();
    final heard = <int, String>{};
    // Таймер тикает 4 раза в секунду.
    for (var t = 60 * 4; t >= 0; t--) {
      final left = (t + 3) ~/ 4;
      final cue = cues.update(left, play: false);
      if (cue != null) heard[left] = cue;
    }
    expect(heard, {
      15: 'warn',
      5: 'tick',
      4: 'tick',
      3: 'tick',
      2: 'tick',
      1: 'tick',
      0: 'end',
    });
  });

  test('пропуск секунд (фон) не догоняет старые сигналы, без тона в конце', () {
    final cues = CountdownCues(endTone: false);
    cues.update(40, play: false);
    expect(cues.update(12, play: false), 'warn');
    expect(cues.update(3, play: false), 'tick');
    expect(cues.update(0, play: false), isNull);
  });
}
