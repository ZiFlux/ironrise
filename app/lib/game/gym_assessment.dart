import '../state/hero.dart' show Sex;
import 'exercise_catalog.dart';
import 'session_builder.dart' show TrainingLevel;

/// Оценочная тренировка в зале (п. 158): по одному тренажёру на группу мышц,
/// один рабочий подход «до 1–2 в запасе». Не тест на максимум: разовый максимум
/// считаем по формуле Эпли, а по нему — уровень по группам и стартовые веса.
///
/// Тренажёры выбраны безопасные (траектория задана), кроме жима гантелей сидя:
/// тренажёра для плеч в базе нет, а гантели есть в любом зале.
enum GymTestItem {
  legs(
    'leg_press',
    'Ноги',
    'Стопы на ширине плеч, колени не сводятся внутрь, поясница прижата к спинке. '
        'Колени в верхней точке не выпрямляй до щелчка.',
  ),
  chest(
    'machine_chest_press',
    'Грудь',
    'Ручки на уровне середины груди, лопатки сведены и прижаты к спинке. '
        'Локти не выпрямляй до конца.',
  ),
  backVertical(
    'lat_pulldown',
    'Спина: широчайшие',
    'Хват чуть шире плеч, тяни к верху груди, локти вниз. Корпусом не раскачивайся.',
  ),
  backHorizontal(
    'seated_cable_row',
    'Спина: середина',
    'Спина прямая, тяни к животу, в конце сведи лопатки. Корпус почти неподвижен.',
  ),
  shoulders(
    'db_shoulder_press',
    'Плечи',
    'Сидя со спинкой, гантели от уровня ушей вверх, без прогиба в пояснице. '
        'Вес — одной гантели.',
  ),
  hamstrings(
    'leg_curl',
    'Задняя поверхность бедра',
    'Валик над пятками, таз прижат. Сгибай плавно, опускай медленно, без рывков.',
  ),
  biceps(
    'cable_curl',
    'Бицепс',
    'Локти прижаты к корпусу и не уходят вперёд, спина не раскачивается.',
  ),
  triceps(
    'triceps_pushdown',
    'Трицепс',
    'Локти прижаты к бокам, двигаются только предплечья. Внизу — полное разгибание.',
  );

  const GymTestItem(this.exerciseId, this.group, this.how);

  final String exerciseId;

  /// Группа мышц — заголовок шага и строка итога.
  final String group;
  final String how;

  Exercise get exercise => ExerciseCatalog.byId(exerciseId);

  /// Гантель: вес одной, шаг 1 кг; тренажёры — 2,5 кг.
  bool get perDumbbell => exerciseId.startsWith('db_');
}

/// Как выбрать вес: чтобы вышло 6–12 повторов. Больше 15 — оценка неточна.
const gymTestRepsMin = 6;
const gymTestRepsMax = 12;
const gymTestRepsTooMany = 15;

/// Отдых между упражнениями.
const gymTestRest = Duration(minutes: 2);

/// Подход: вес и повторы до 1–2 в запасе. null в результате — тренажёр пропущен.
typedef GymTestSet = ({double weight, int reps});

/// Расчётный разовый максимум: Эпли с поправкой на запас (≈ 1 повтор).
double gymOneRepMax(GymTestSet s) => s.weight * (1 + (s.reps + 1) / 30);

/// Пороги «средний» и «опытный» в долях веса тела (разовый максимум / вес).
/// Ниже первого — «новичок». Ориентир по таблицам силовых нормативов для
/// тренажёров; тренажёры в залах разные, поэтому уровень — по большинству групп.
(double, double) gymThresholds(GymTestItem item, Sex? sex) {
  final f = sex == Sex.female;
  return switch (item) {
    GymTestItem.legs => f ? (1.0, 1.8) : (1.5, 2.5),
    GymTestItem.chest => f ? (0.4, 0.7) : (0.75, 1.15),
    GymTestItem.backVertical => f ? (0.45, 0.75) : (0.75, 1.1),
    GymTestItem.backHorizontal => f ? (0.45, 0.75) : (0.75, 1.1),
    GymTestItem.shoulders => f ? (0.1, 0.18) : (0.2, 0.32),
    GymTestItem.hamstrings => f ? (0.35, 0.6) : (0.5, 0.8),
    GymTestItem.biceps => f ? (0.15, 0.3) : (0.3, 0.5),
    GymTestItem.triceps => f ? (0.2, 0.35) : (0.35, 0.6),
  };
}

/// Вес тела, если его не указали: средний взрослый.
double defaultBodyWeight(Sex? sex) => sex == Sex.female ? 62 : 78;

TrainingLevel gymLevelOf(
  GymTestItem item,
  GymTestSet set,
  double bodyWeight,
  Sex? sex,
) {
  final ratio = gymOneRepMax(set) / bodyWeight;
  final (mid, high) = gymThresholds(item, sex);
  return ratio >= high
      ? TrainingLevel.advanced
      : ratio >= mid
      ? TrainingLevel.intermediate
      : TrainingLevel.novice;
}

/// Результат оценки в зале.
class GymTestResult {
  const GymTestResult({
    required this.at,
    required this.bodyWeight,
    required this.sets,
  });

  final DateTime at;

  /// Вес тела на момент оценки — от него доли.
  final double bodyWeight;
  final Map<GymTestItem, GymTestSet> sets;

  /// Уровень по группам (только сделанные).
  Map<GymTestItem, TrainingLevel> levels(Sex? sex) => {
    for (final e in sets.entries)
      e.key: gymLevelOf(e.key, e.value, bodyWeight, sex),
  };

  /// Общий уровень — по большинству групп, при равенстве ниже: лучше недогрузить.
  /// Меньше трёх групп — оценивать не по чему, остаётся «новичок».
  TrainingLevel level(Sex? sex) {
    final votes = levels(sex).values.toList();
    if (votes.length < 3) return TrainingLevel.novice;
    var best = TrainingLevel.novice;
    var bestCount = 0;
    for (final l in TrainingLevel.values) {
      final c = votes.where((v) => v == l).length;
      if (c > bestCount) {
        best = l;
        bestCount = c;
      }
    }
    return best;
  }

  /// Стартовые рабочие веса: проверенные упражнения и похожие на них.
  Map<String, double> startWeights() {
    final out = <String, double>{};
    for (final e in sets.entries) {
      final working = gymOneRepMax(e.value) * workingShare;
      out[e.key.exerciseId] = roundWeightDown(e.key.exerciseId, working);
      for (final (id, k) in gymRelated[e.key] ?? const <(String, double)>[]) {
        if (ExerciseCatalog.tryById(id) == null) continue;
        out[id] = roundWeightDown(id, working * k);
      }
    }
    out.removeWhere((_, w) => w <= 0);
    return out;
  }

  Map<String, dynamic> toJson() => {
    'at': at.toIso8601String(),
    'bodyWeight': bodyWeight,
    'sets': {
      for (final e in sets.entries)
        e.key.name: {'weight': e.value.weight, 'reps': e.value.reps},
    },
  };

  factory GymTestResult.fromJson(Map<String, dynamic> j) {
    final raw = Map<String, dynamic>.from(j['sets'] as Map? ?? const {});
    return GymTestResult(
      at: DateTime.parse(j['at'] as String),
      bodyWeight: (j['bodyWeight'] as num).toDouble(),
      sets: {
        for (final item in GymTestItem.values)
          if (raw[item.name] case final Map s)
            item: (
              weight: (s['weight'] as num).toDouble(),
              reps: (s['reps'] as num).toInt(),
            ),
      },
    );
  }
}

/// Рабочий вес на 8–12 повторов с 2 в запасе ≈ 70 % разового максимума
/// (Эпли: 1 / (1 + 12/30) ≈ 0,71), чуть ниже — первая неделя с запасом.
const workingShare = 0.7;

/// Вниз до шага: гантели — 1 кг, остальное — 2,5 кг. Не меньше одного шага.
double roundWeightDown(String exerciseId, double kg) {
  final step = exerciseId.startsWith('db_') || _dumbbellIds.contains(exerciseId)
      ? 1.0
      : 2.5;
  final r = (kg / step).floor() * step;
  return r < step ? step : r;
}

const _dumbbellIds = {
  'hammer_curl',
  'concentration_curl',
  'lateral_raise',
  'front_raise',
  'rear_delt_fly',
  'rotating_db_press',
  'chest_supported_row',
  'incline_db_press',
  'overhead_db_extension',
  'french_press',
};

/// Похожие упражнения: доля рабочего веса проверенного. Ориентир для первой
/// тренировки — дальше вес подстроится по подходам (п. 154).
const gymRelated = <GymTestItem, List<(String, double)>>{
  GymTestItem.legs: [('hack_squat', 0.5), ('leg_extension', 0.3)],
  GymTestItem.chest: [
    ('bench_press', 0.75),
    ('db_bench_press', 0.3),
    ('incline_db_press', 0.25),
    ('pec_deck', 0.5),
  ],
  GymTestItem.backVertical: [
    ('close_grip_pulldown', 1.0),
    ('straight_arm_pulldown', 0.45),
  ],
  GymTestItem.backHorizontal: [
    ('db_row', 0.4),
    ('chest_supported_row', 0.3),
    ('face_pull', 0.35),
  ],
  GymTestItem.shoulders: [
    ('rotating_db_press', 0.9),
    ('lateral_raise', 0.3),
    ('rear_delt_fly', 0.3),
  ],
  GymTestItem.hamstrings: [('lying_leg_curl', 1.0), ('seated_leg_curl', 1.0)],
  GymTestItem.biceps: [
    ('db_curl', 0.45),
    ('hammer_curl', 0.5),
    ('preacher_curl', 0.7),
  ],
  GymTestItem.triceps: [
    ('cable_overhead_extension', 0.7),
    ('overhead_db_extension', 0.5),
  ],
};
