/// Единица веса снарядов (п. 154): килограммы или фунты. Хранится и уходит на
/// сервер всегда в килограммах — фунты только для показа и ввода.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/format.dart';
import 'providers.dart';

const _unitKey = 'weight_unit_v1';

class WeightUnitNotifier extends Notifier<WeightUnit> {
  @override
  WeightUnit build() {
    final unit = ref.read(prefsProvider).getString(_unitKey) == 'lb'
        ? WeightUnit.lb
        : WeightUnit.kg;
    displayWeightUnit = unit;
    return unit;
  }

  Future<void> set(WeightUnit unit) async {
    displayWeightUnit = unit;
    state = unit;
    await ref.read(prefsProvider).setString(_unitKey, unit.name);
  }
}

final weightUnitProvider = NotifierProvider<WeightUnitNotifier, WeightUnit>(
  WeightUnitNotifier.new,
);
