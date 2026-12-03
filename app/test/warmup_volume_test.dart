import 'package:flutter_test/flutter_test.dart';
import 'package:ironrise/game/exercise_catalog.dart';
import 'package:ironrise/game/program.dart';
import 'package:ironrise/game/warmup.dart';

void main() {
  final legs = [
    ExerciseCatalog.byId('barbell_squat'),
    ExerciseCatalog.byId('romanian_deadlift'),
  ];

  test(
    'без «кошки-коровы»; объём меняет число движений, но разминка остаётся',
    () {
      final short = Warmup.forExercises(
        legs,
        Equipment.gym,
        volume: WarmupVolume.short,
      );
      final std = Warmup.forExercises(legs, Equipment.gym);
      final full = Warmup.forExercises(
        legs,
        Equipment.gym,
        volume: WarmupVolume.full,
      );
      for (final w in [short, std, full]) {
        expect(w.map((m) => m.id), isNot(contains('warm_cat_cow')));
        expect(w.first.isCardio, isTrue, reason: 'кардио есть всегда');
      }
      expect(short.length, lessThan(std.length));
      expect(full.length, greaterThan(std.length));
      expect(short.length, greaterThanOrEqualTo(5));
    },
  );

  test('короткая — суставы, нагруженные сегодня', () {
    final zones = Warmup.forExercises(
      legs,
      Equipment.gym,
      volume: WarmupVolume.short,
    ).map((m) => m.general).whereType<String>().toSet();
    expect(zones, containsAll(['knees', 'hips']));
  });

  test('замена — то же место в разминке, без уже выбранных', () {
    final std = Warmup.forExercises(legs, Equipment.gym);
    final cardio = std.first;
    final options = Warmup.swapOptions(
      cardio,
      Equipment.gym,
      std.map((m) => m.id),
    );
    expect(options, isNotEmpty);
    expect(options.every((m) => m.isCardio), isTrue);
    expect(options.map((m) => m.id), isNot(contains(cardio.id)));
  });
}
