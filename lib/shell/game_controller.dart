import 'package:flutter/foundation.dart';

import '../core/game_engine.dart';
import '../core/game_setup.dart';
import '../core/player.dart';

/// Drives one round of any game.
///
/// Extracted in Step 3. Imposter's controller and Spyfall's were about to be
/// the same forty lines twice, and the duplication was the dangerous kind:
/// both copies implement architecture rules #3 and #4, so a divergence between
/// them would be a *security* difference, not a cosmetic one. One game leaking
/// raw state while the other doesn't is exactly the bug nobody notices.
///
/// It generalises safely because it is parameterised by [GameEngine] itself —
/// this isn't a guess at what games have in common, it's the interface they
/// already share.
///
/// The two rules it enforces for every game, permanently:
///
///  * **#3** — there is no `get state`. [_state] is private and the only way
///    to read the round is [viewFor], which returns the engine's filtered
///    per-player view. A widget cannot accidentally read another player's hand
///    because it is never given the chance.
///
///  * **#4** — [submit] is the single mutation path. Every move, from every
///    source, goes through `engine.applyMove`. When Step 9 adds remote
///    clients, their moves land here too, so the local and networked paths
///    cannot drift.
///
/// Dart note: three type parameters mirroring the engine's. Dart generics are
/// reified — unlike TypeScript's, they exist at runtime — so `MoveAccepted<S>`
/// really does carry its type and the `switch` below is genuinely type-safe.
class GameController<S extends Object, M extends Object, V extends Object>
    extends ChangeNotifier {
  GameController({required this.engine, required GameSetup setup})
    : _setup = setup {
    _state = engine.createInitialState(setup);
  }

  final GameEngine<S, M, V> engine;
  final GameSetup _setup;
  late S _state;

  /// Why the last move bounced, or null. In normal play this stays null: the
  /// UI shouldn't offer illegal moves. It exists so a bug surfaces instead of
  /// the screen silently doing nothing.
  String? lastRejection;

  List<Player> get players => _setup.players;

  Player playerById(PlayerId id) => players.firstWhere((p) => p.id == id);

  /// The only window into the round.
  V viewFor(PlayerId viewer) => engine.viewFor(_state, viewer);

  bool get isComplete => engine.isComplete(_state);

  Map<PlayerId, int> get roundScores => engine.roundScores(_state);

  /// For subclasses that need to expose game-specific derived facts — whose
  /// turn it is, which phase is active.
  ///
  /// Dart note: `@protected` is advisory. It's enforced by the analyzer (a
  /// lint fires if outside code touches it), not by the runtime — closer to
  /// TypeScript's `private` than to Java's. Good enough: the point is to make
  /// the intent explicit and catch mistakes at build time.
  @protected
  S get state => _state;

  /// Who is entitled to send [move] right now.
  ///
  /// The host needs this to check a packet's sender against the move inside
  /// it, and it lives here rather than on the caller because [_state] is
  /// private — asking the engine directly would mean handing the raw round out
  /// through the front door that rule #3 exists to keep shut.
  MoveAuthority authorityOf(M move) => engine.authorityOf(_state, move);

  /// The single entry point for every action.
  bool submit(M move) {
    switch (engine.applyMove(_state, move)) {
      case MoveAccepted(:final state):
        _state = state;
        lastRejection = null;
        notifyListeners();
        return true;

      case MoveRejected(:final reason):
        // Returned, never thrown. A rejected move is a legitimate answer, and
        // in Step 9 a malformed packet from a client must not crash the host.
        lastRejection = reason;
        if (kDebugMode) {
          debugPrint('${engine.runtimeType} rejected move: $reason');
        }
        notifyListeners();
        return false;
    }
  }
}
