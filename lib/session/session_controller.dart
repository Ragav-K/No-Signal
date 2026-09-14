import 'package:flutter/foundation.dart';

import '../core/player.dart';
import 'session_store.dart';

/// The roster and the scoreboard — the things that outlive any single round.
///
/// Deliberately knows nothing about any specific game. It holds people and
/// points; games hand it points at the end of a round and it does the adding.
///
/// Dart note: `ChangeNotifier` is Flutter's minimal observable. Call
/// `notifyListeners()` and any widget listening rebuilds. Roughly a React
/// context holding state plus a forced re-render, without the hooks.
class SessionController extends ChangeNotifier {
  SessionController({SessionStore? store}) : _store = store ?? SessionStore();

  final SessionStore _store;

  final List<Player> _players = [];
  final Map<PlayerId, int> _scores = {};
  bool _loaded = false;

  /// Monotonic counter behind player ids.
  ///
  /// The first version of this used `DateTime.now().microsecondsSinceEpoch`
  /// alone, which looks unique and isn't: adding several players in the same
  /// microsecond — a fast typist, or a test — produced *identical ids*. Player
  /// equality is id-based, so two people silently became one and shared a
  /// score. Caught by `session_controller_test.dart`.
  int _idCounter = 0;

  /// In-flight persistence, exposed so tests (and shutdown paths) can wait for
  /// the disk write to land. Normal UI code never awaits this.
  Future<void>? _pendingWrite;
  Future<void> flushWrites() async => _pendingWrite;

  /// Dart note: `List.unmodifiable` returns a view that throws on mutation.
  /// It stops a widget from reaching in and calling `.add()` on the roster —
  /// all changes have to go through the methods below, which persist and
  /// notify. Cheap enforcement of a single write path.
  List<Player> get players => List.unmodifiable(_players);
  Map<PlayerId, int> get scores => Map.unmodifiable(_scores);
  bool get isLoaded => _loaded;
  int get playerCount => _players.length;

  Future<void> init() async {
    final data = await _store.load();
    _players
      ..clear()
      ..addAll(data.players);
    _scores
      ..clear()
      ..addAll(data.scores);
    // Restart the counter past anything already on disk so a player added
    // after a reload can't be handed an id that already exists.
    _idCounter = _players.length;
    _loaded = true;
    notifyListeners();
  }

  int scoreOf(PlayerId id) => _scores[id] ?? 0;

  /// Players sorted by score, highest first. Ties keep roster order, so the
  /// scoreboard doesn't jitter between rounds.
  List<Player> get ranked {
    final copy = [..._players];
    copy.sort((a, b) => scoreOf(b.id).compareTo(scoreOf(a.id)));
    return copy;
  }

  bool addPlayer(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    // Duplicate names are allowed (two Sams), but not an exact repeat, which
    // is nearly always a double-tap rather than a real second person.
    if (_players.any((p) => p.name.toLowerCase() == trimmed.toLowerCase())) {
      return false;
    }
    _players.add(
      Player(
        id: 'p${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}',
        name: trimmed,
      ),
    );
    _persist();
    return true;
  }

  void removePlayer(PlayerId id) {
    _players.removeWhere((p) => p.id == id);
    _scores.remove(id);
    _persist();
  }

  void renamePlayer(PlayerId id, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final i = _players.indexWhere((p) => p.id == id);
    if (i == -1) return;
    _players[i] = _players[i].copyWith(name: trimmed);
    _persist();
  }

  /// Reordering matters: turn order in a pass-and-play game follows the roster,
  /// and people want it to match who's actually sitting where.
  ///
  /// [newIndex] is expected to be the *final* destination index. Flutter's
  /// newer `onReorderItem` callback already accounts for the removed item;
  /// the older `onReorder` did not and needed a manual `-1`. Don't reintroduce
  /// that adjustment here or drags downward will land one slot short.
  void reorder(int oldIndex, int newIndex) {
    final p = _players.removeAt(oldIndex);
    _players.insert(newIndex, p);
    _persist();
  }

  /// Fold one round's results into the running totals.
  void applyRoundScores(Map<PlayerId, int> delta) {
    delta.forEach((id, points) {
      _scores[id] = (_scores[id] ?? 0) + points;
    });
    _persist();
  }

  void resetScores() {
    _scores.clear();
    _persist();
  }

  void clearAll() {
    _players.clear();
    _scores.clear();
    _persist();
  }

  void _persist() {
    notifyListeners();
    // Fire-and-forget: the UI must never wait on disk. If a write fails the
    // in-memory state is still correct for this session. The future is kept
    // so callers that genuinely need durability can await `flushWrites()`.
    _pendingWrite = _store.save(players: _players, scores: _scores);
  }
}
