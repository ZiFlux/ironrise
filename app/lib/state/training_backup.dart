/// Копия прогресса тренировок на сервере (п. 153): программа, рабочие веса,
/// рекорды, входная тренировка, журнал, параметры тела. Без неё выход из аккаунта
/// и «Стереть данные» обнуляли программу: с сервера возвращались только опыт,
/// монеты и вещи.
///
/// Правила:
/// - данные на телефоне помечены владельцем (e-mail): чужой прогресс не уходит
///   в другой аккаунт, а при входе в другой аккаунт заменяется его копией;
/// - при входе копия с сервера главнее, если на телефоне нет неотправленных правок
///   того же аккаунта;
/// - при синхронизации: правки на телефоне — отправить, на сервере новее (другой
///   телефон) — забрать;
/// - данные о здоровье без согласия не уходят (сервер вычищает их ещё раз).
library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../net/api_client.dart';
import '../net/app_log.dart';
import 'account_state.dart';
import 'consent_state.dart';
import 'entry_test_state.dart';
import 'favorites_state.dart';
import 'hero.dart';
import 'program_state.dart';
import 'providers.dart';
import 'records_state.dart';
import 'rest_state.dart';
import 'training_log.dart';
import 'wellbeing_consent.dart';

/// Версия формата копии.
const trainingBackupVersion = 1;

const _ownerKey = 'training_owner_v1';
const _pushedKey = 'training_pushed_v1';
const _seenAtKey = 'training_seen_at_v1';

/// Разделы копии → ключи на телефоне (JSON-строки).
const _jsonSections = {
  'program': 'program_v1',
  'records': 'records_v1',
  'entryTests': 'entry_tests_v1',
  'gymTests': 'gym_tests_v1',
  'log': 'training_log_v1',
  'circuitRest': 'circuit_rest_v1',
};
const _favoritesKey = 'favorite_exercises_v1';
const _restKey = 'rest_seconds_v1';

/// Хеш FNV-1a: String.hashCode не обязан совпадать между запусками.
String backupHash(String s) {
  var h = 0x811c9dc5;
  for (final c in utf8.encode(s)) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h.toRadixString(16);
}

/// Убрать данные о здоровье, на которые нет согласия (как sanitizeTrainingState на сервере).
Map<String, dynamic> sanitizeBackup(
  Map<String, dynamic> data, {
  required bool health,
  required bool wellbeing,
}) {
  final out = {...data};
  if (!health) {
    if (out['body'] case final Map body) {
      out['body'] = {...body}..remove('restingHeartRate');
    }
    if (out['log'] case final List log) {
      out['log'] = [
        for (final w in log)
          w is Map
              ? ({...w}
                  ..remove('avgHr')
                  ..remove('maxHr'))
              : w,
      ];
    }
  }
  if (!wellbeing) {
    if (out['program'] case final Map program) {
      out['program'] = {...program}..remove('painReports');
    }
  }
  return out;
}

/// Есть ли в копии настоящий прогресс (а не только что созданный герой).
bool backupHasProgress(Map<String, dynamic> data) {
  final program = data['program'];
  final done = program is Map ? (program['completedWorkouts'] as num? ?? 0) : 0;
  final log = data['log'];
  final tests = data['entryTests'];
  return done > 0 ||
      (log is List && log.isNotEmpty) ||
      (tests is List && tests.isNotEmpty);
}

class TrainingBackup {
  TrainingBackup(this.ref);

  final Ref ref;
  bool _busy = false;

  ApiClient get _api => ref.read(apiProvider);

  /// Снимок того, что сейчас на телефоне.
  Map<String, dynamic> collect() {
    final prefs = ref.read(prefsProvider);
    final data = <String, dynamic>{};
    final hero = ref.read(heroProvider);
    if (hero != null) data['body'] = hero.body.toJson();
    for (final MapEntry(key: section, value: key) in _jsonSections.entries) {
      final raw = prefs.getString(key);
      if (raw == null) continue;
      try {
        data[section] = jsonDecode(raw);
      } catch (_) {}
    }
    final favorites = prefs.getStringList(_favoritesKey);
    if (favorites != null) data['favorites'] = favorites;
    final rest = prefs.getInt(_restKey);
    if (rest != null) data['rest'] = rest;
    final risk = prefs.getBool(healthRiskKey);
    if (risk != null) data['healthRisk'] = risk;
    return sanitizeBackup(
      data,
      health: ref.read(healthConsentProvider).allowsPulse,
      wellbeing: ref.read(wellbeingConsentProvider) == true,
    );
  }

  String _hash() => backupHash(jsonEncode(collect()));

  /// На телефоне есть правки, которых нет на сервере.
  bool get dirty => ref.read(prefsProvider).getString(_pushedKey) != _hash();

  /// Положить копию с сервера на телефон и перечитать состояния.
  Future<void> apply(Map<String, dynamic> data) async {
    final prefs = ref.read(prefsProvider);
    for (final MapEntry(key: section, value: key) in _jsonSections.entries) {
      var value = data[section];
      // Жалобы на боль без согласия на сервер не уходили — свои не теряем.
      if (section == 'program' &&
          value is Map &&
          !value.containsKey('painReports')) {
        final local = prefs.getString(key);
        if (local != null) {
          try {
            final pains = (jsonDecode(local) as Map)['painReports'];
            if (pains != null) value = {...value, 'painReports': pains};
          } catch (_) {}
        }
      }
      value == null
          ? await prefs.remove(key)
          : await prefs.setString(key, jsonEncode(value));
    }
    final favorites = data['favorites'];
    favorites is List
        ? await prefs.setStringList(_favoritesKey, favorites.cast<String>())
        : await prefs.remove(_favoritesKey);
    final rest = data['rest'];
    rest is num
        ? await prefs.setInt(_restKey, rest.toInt())
        : await prefs.remove(_restKey);
    final risk = data['healthRisk'];
    if (risk is bool) await prefs.setBool(healthRiskKey, risk);
    final hero = ref.read(heroProvider);
    if (hero != null && data['body'] is Map) {
      // Пульс покоя без согласия на сервер не уходил — оставляем свой.
      final body = <String, dynamic>{
        ...hero.body.toJson(),
        ...Map<String, dynamic>.from(data['body'] as Map),
      };
      try {
        await ref
            .read(heroProvider.notifier)
            .save(hero.copyWith(body: BodyStats.fromJson(body)));
      } catch (_) {}
    }
    for (final provider in [
      programProvider,
      recordsProvider,
      entryTestProvider,
      gymTestProvider,
      trainingLogProvider,
      favoritesProvider,
      restSettingProvider,
      circuitRestProvider,
    ]) {
      ref.invalidate(provider);
    }
  }

  /// Стереть прогресс тренировок на телефоне (он принадлежал другому аккаунту).
  Future<void> _clearLocal() => apply(const {});

  Future<void> _markSynced(String? at) async {
    final prefs = ref.read(prefsProvider);
    await prefs.setString(_pushedKey, _hash());
    if (at != null) await prefs.setString(_seenAtKey, at);
  }

  Future<void> _push() async {
    final res = await _api.put('/v1/me/training-state', {
      'version': trainingBackupVersion,
      'data': collect(),
    });
    await _markSynced(res['updatedAt'] as String?);
  }

  Future<bool> _pull() async {
    final res = await _api.get('/v1/me/training-state');
    final data = res['data'];
    if (data is! Map) return false;
    await apply(Map<String, dynamic>.from(data));
    await _markSynced(res['updatedAt'] as String?);
    return true;
  }

  /// Сразу после входа: решить, чей прогресс главнее, и отметить владельца.
  Future<void> afterLogin(String email) async {
    final prefs = ref.read(prefsProvider);
    final owner = prefs.getString(_ownerKey);
    try {
      final res = await _api.get('/v1/me/training-state');
      final remote = res['data'];
      final mineUnsent = owner == email && dirty;
      if (remote is Map && !mineUnsent) {
        await apply(Map<String, dynamic>.from(remote));
        await _markSynced(res['updatedAt'] as String?);
      } else if (remote is! Map && owner != null && owner != email) {
        // Прогресс другого аккаунта, а у этого копии нет — начинаем с чистого листа.
        await _clearLocal();
        await prefs.setString(_ownerKey, email);
        await _push();
      } else {
        await prefs.setString(_ownerKey, email);
        await _push();
      }
      await prefs.setString(_ownerKey, email);
    } on ApiException catch (e) {
      // Нет сети — решим при следующей синхронизации (владелец пока не меняется).
      AppLog.warn('training backup after login: ${e.message}');
    }
  }

  /// Во время синхронизации: [serverAt] — trainingStateAt из /v1/me.
  Future<void> sync(String email, String? serverAt) async {
    if (_busy) return;
    _busy = true;
    try {
      final prefs = ref.read(prefsProvider);
      final owner = prefs.getString(_ownerKey);
      if (owner != email) {
        // Вход был до этой версии или без сети — разобраться, как при входе.
        await afterLogin(email);
        return;
      }
      final seen = prefs.getString(_seenAtKey);
      final localDirty = dirty;
      if (serverAt != null && serverAt != seen && !localDirty) {
        await _pull(); // сохранили на другом телефоне
      } else if (localDirty) {
        await _push();
      }
    } on ApiException catch (e) {
      if (!e.isNetwork) AppLog.warn('training backup: ${e.message}');
    } finally {
      _busy = false;
    }
  }
}

final trainingBackupProvider = Provider<TrainingBackup>(TrainingBackup.new);
