import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/player.dart';

/// Local persistence for the session. Entirely on-device: `shared_preferences`
/// is a thin wrapper over Android's SharedPreferences XML. Nothing leaves the
/// phone, which is the point of the whole app.
class SessionStore {
  static const _kPlayers = 'session.players';
  static const _kScores = 'session.scores';

  Future<({List<Player> players, Map<PlayerId, int> scores})> load() async {
    final prefs = await SharedPreferences.getInstance();

    final playersRaw = prefs.getString(_kPlayers);
    final scoresRaw = prefs.getString(_kScores);

    final players = playersRaw == null
        ? <Player>[]
        : (jsonDecode(playersRaw) as List)
              .map((e) => Player.fromJson(e as Map<String, Object?>))
              .toList();

    final scores = scoresRaw == null
        ? <PlayerId, int>{}
        : (jsonDecode(scoresRaw) as Map<String, Object?>).map(
            (k, v) => MapEntry(k, v as int),
          );

    // Dart note: the return type `({List<Player> players, Map<...> scores})` is
    // a *record* (Dart 3) — an anonymous tuple with named fields. It's the
    // lightweight way to return two values without inventing a class, much
    // like returning `{players, scores}` in TypeScript.
    return (players: players, scores: scores);
  }

  Future<void> save({
    required List<Player> players,
    required Map<PlayerId, int> scores,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kPlayers,
      jsonEncode(players.map((p) => p.toJson()).toList()),
    );
    await prefs.setString(_kScores, jsonEncode(scores));
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPlayers);
    await prefs.remove(_kScores);
  }
}
