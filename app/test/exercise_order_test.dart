import 'package:flutter_test/flutter_test.dart';
import 'package:ironrise/game/exercise_catalog.dart';
import 'package:ironrise/game/muscles.dart';
import 'package:ironrise/game/session_builder.dart';

({Exercise exercise, bool compound}) _e(String id, bool compound) =>
    (exercise: ExerciseCatalog.byId(id), compound: compound);

void main() {
  test('порядок: база первой, мышцы чередуются, изоляция и пресс — к концу', () {
    final out = SessionBuilder.alternate([
      _e('db_curl', false),
      _e('bench_press', true),
      _e('crunches', false),
      _e('barbell_squat', true),
      _e('db_fly', false),
      _e('barbell_row', true),
    ]);
    final ids = [for (final c in out) c.exercise.id];
    expect(ids.first, 'barbell_squat', reason: 'тяжёлая база ног — пока свежий');
    expect(ids.last, 'crunches', reason: 'пресс — в конце');
    expect(
      ids.indexOf('db_fly'),
      greaterThan(ids.indexOf('bench_press')),
      reason: 'изоляция груди после жима',
    );
    for (var i = 1; i < ids.length; i++) {
      expect(
        primaryMuscleOf(ids[i]),
        isNot(primaryMuscleOf(ids[i - 1])),
        reason: '${ids[i - 1]} → ${ids[i]}: мышца должна отдыхать',
      );
    }
  });
}
