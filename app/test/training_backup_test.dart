import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ironrise/avatar/avatar_look.dart';
import 'package:ironrise/game/training_format.dart';
import 'package:ironrise/net/api_client.dart';
import 'package:ironrise/state/account_state.dart';
import 'package:ironrise/state/hero.dart';
import 'package:ironrise/state/program_state.dart';
import 'package:ironrise/state/providers.dart';
import 'package:ironrise/state/training_backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Сервер в памяти: копия прогресса одного аккаунта (п. 153).
class _FakeServer extends ApiClient {
  _FakeServer() : super(TokenStore(), baseUrl: 'http://test');

  Map<String, dynamic>? copy;
  String? at;
  int puts = 0;

  @override
  Future<Map<String, dynamic>> get(String path) async {
    expect(path, '/v1/me/training-state');
    return {'data': copy, 'updatedAt': at};
  }

  @override
  Future<Map<String, dynamic>> put(
    String path,
    Map<String, dynamic> body,
  ) async {
    expect(path, '/v1/me/training-state');
    puts++;
    copy = jsonDecode(jsonEncode(body['data'])) as Map<String, dynamic>;
    at = '2026-12-03T10:00:0${puts}Z';
    return {'updatedAt': at};
  }
}

HeroProfile _hero({int? restingHr, int age = 30}) => HeroProfile.create(
  nickname: 'Тест',
  goal: Goal.values.first,
  format: TrainingFormat.fullBody,
  trainingDays: [0, 2, 4],
  body: BodyStats(age: age, restingHeartRate: restingHr, heightCm: 180),
  avatarSex: AvatarSex.male,
);

Future<ProviderContainer> _phone(
  _FakeServer server,
  Map<String, Object> prefs,
) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  return ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(p),
      apiProvider.overrideWithValue(server),
    ],
  );
}

String _program(int done) =>
    jsonEncode({...const UserProgram().toJson(), 'completedWorkouts': done});

void main() {
  test(
    'выйти → стереть данные → войти: программа возвращается с сервера',
    () async {
      final server = _FakeServer();
      // Телефон с прогрессом: 12 тренировок, рекорды.
      final before = await _phone(server, {
        'hero_v1': _hero().encode(),
        'program_v1': _program(12),
        'records_v1': jsonEncode({'bench': 80}),
      });
      await before.read(trainingBackupProvider).afterLogin('me@x.ru');
      expect(server.copy?['program']['completedWorkouts'], 12);

      // Стёрли всё, прошли онбординг заново (новый пустой герой), вошли.
      final after = await _phone(server, {
        'hero_v1': _hero(age: 99).encode(),
        'program_v1': _program(0),
      });
      await after.read(trainingBackupProvider).afterLogin('me@x.ru');
      expect(after.read(programProvider).completedWorkouts, 12);
      expect(after.read(heroProvider)!.body.age, 30);
      expect(after.read(heroProvider)!.body.heightCm, 180);
      final prefs = after.read(prefsProvider);
      expect(jsonDecode(prefs.getString('records_v1')!), {'bench': 80});
    },
  );

  test(
    'прогресс другого аккаунта не уходит в новый — телефон начинает с чистого',
    () async {
      final server = _FakeServer();
      final c = await _phone(server, {
        'hero_v1': _hero().encode(),
        'program_v1': _program(7),
        'training_owner_v1': 'a@x.ru',
      });
      await c.read(trainingBackupProvider).afterLogin('b@x.ru');
      expect(c.read(programProvider).completedWorkouts, 0);
      expect(server.copy?['program'], isNull);
      expect(c.read(prefsProvider).getString('training_owner_v1'), 'b@x.ru');
    },
  );

  test(
    'неотправленные правки своего аккаунта при входе не затираются',
    () async {
      final server = _FakeServer()
        ..copy = {'program': jsonDecode(_program(3))}
        ..at = 'old';
      final c = await _phone(server, {
        'hero_v1': _hero().encode(),
        'program_v1': _program(5),
        'training_owner_v1': 'me@x.ru',
      });
      await c.read(trainingBackupProvider).afterLogin('me@x.ru');
      expect(c.read(programProvider).completedWorkouts, 5);
      expect(server.copy?['program']['completedWorkouts'], 5);
    },
  );

  test(
    'синхронизация: правки — на сервер, копия с другого телефона — сюда',
    () async {
      final server = _FakeServer();
      final c = await _phone(server, {
        'hero_v1': _hero().encode(),
        'program_v1': _program(1),
        'training_owner_v1': 'me@x.ru',
      });
      final backup = c.read(trainingBackupProvider);
      await backup.sync('me@x.ru', null);
      expect(server.puts, 1);
      await backup.sync('me@x.ru', server.at);
      expect(server.puts, 1, reason: 'без изменений не отправляем');
      // Другой телефон сохранил больше тренировок.
      server
        ..copy = {...server.copy!, 'program': jsonDecode(_program(9))}
        ..at = 'newer';
      await backup.sync('me@x.ru', 'newer');
      expect(c.read(programProvider).completedWorkouts, 9);
      expect(server.puts, 1);
    },
  );

  test('без согласия на пульс пульс покоя и пульс тренировок не уходят', () {
    final out = sanitizeBackup(
      {
        'body': {'age': 30, 'restingHeartRate': 60},
        'log': [
          {'xp': 5, 'avgHr': 120, 'maxHr': 150},
        ],
        'program': {
          'painReports': [1],
        },
      },
      health: false,
      wellbeing: false,
    );
    expect(out['body'], {'age': 30});
    expect(out['log'], [
      {'xp': 5},
    ]);
    expect(out['program'], <String, dynamic>{});
  });

  test('хеш копии стабилен и различает содержимое', () {
    expect(backupHash('abc'), backupHash('abc'));
    expect(backupHash('abc'), isNot(backupHash('abd')));
  });
}
