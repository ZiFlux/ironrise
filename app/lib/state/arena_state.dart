import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../game/duel.dart';
import '../game/league.dart';
import 'api_cache.dart';
import 'server_game.dart';

/// Соперник арены: слепок живого игрока с его рейтингом и дивизионом.
class ArenaRival {
  const ArenaRival({
    required this.fighter,
    required this.rating,
    required this.division,
  });

  final Fighter fighter;
  final int rating;
  final String division;
}

/// Арена (docs/DUELS_2.md): рейтинг бойца, бои на сегодня и соперники.
class ArenaOverview {
  const ArenaOverview({
    required this.rating,
    required this.division,
    required this.fights,
    required this.fightsToday,
    required this.fightsPerDay,
    required this.place,
    required this.rivals,
  });

  final int rating;
  final String division;
  final int fights;
  final int fightsToday;
  final int fightsPerDay;

  /// Место в общем рейтинге арены; null — ещё не было рейтинговых боёв.
  final int? place;
  final List<ArenaRival> rivals;

  int get fightsLeft => (fightsPerDay - fightsToday).clamp(0, fightsPerDay);

  factory ArenaOverview.fromJson(Map<String, dynamic> j) => ArenaOverview(
    rating: (j['rating'] as num).toInt(),
    division: (j['division'] as Map)['title'] as String,
    fights: (j['fights'] as num).toInt(),
    fightsToday: (j['fightsToday'] as num).toInt(),
    fightsPerDay: (j['fightsPerDay'] as num).toInt(),
    place: (j['place'] as num?)?.toInt(),
    rivals: [
      for (final o in j['opponents'] as List)
        ArenaRival(
          fighter: fighterFromJson(Map<String, dynamic>.from(o as Map)),
          rating: (o['rating'] as num).toInt(),
          division: (o['division'] as Map)['title'] as String,
        ),
    ],
  );
}

final arenaProvider = StreamProvider<ArenaOverview>(
  (ref) => cachedGet(
    ref,
    '/v1/arena',
    (raw) => ArenaOverview.fromJson(raw as Map<String, dynamic>),
  ),
);

/// Топ арены: лучшие бойцы по рейтингу (очки — рейтинг) и дивизион каждого.
final arenaTopProvider = StreamProvider<List<LeagueEntry>>(
  (ref) => cachedGet(ref, '/v1/arena/top', (raw) {
    final j = raw as Map<String, dynamic>;
    return [
      for (final e in j['entries'] as List)
        LeagueEntry(
          name: '${e['name']} · ${e['division']}',
          points: (e['rating'] as num).toInt(),
          isPlayer: e['isPlayer'] == true,
        ),
    ];
  }),
);
