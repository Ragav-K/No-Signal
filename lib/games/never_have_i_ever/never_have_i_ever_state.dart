// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum NeverHaveIEverPhase {
  /// A statement is on screen; the group owns up out loud.
  statement,

  result,
}

/// The complete truth about a game.
///
/// Like Truth or Dare, nothing here is secret — the whole point is public
/// confession. Every player's view is identical.
class NeverHaveIEverState {
  final List<PlayerId> playerOrder;

  /// Undrawn statements, shuffled at deal.
  final List<String> deck;

  final String currentStatement;

  /// How many statements each player has owned up to.
  ///
  /// This is the classic "put a finger down" count. Reaching [kFingerLimit]
  /// knocks you out — you have, by the game's logic, lived too much.
  final Map<PlayerId, int> confessions;

  final NeverHaveIEverPhase phase;

  const NeverHaveIEverState({
    required this.playerOrder,
    required this.deck,
    required this.currentStatement,
    required this.confessions,
    required this.phase,
  });

  /// Ten fingers.
  static const kFingerLimit = 10;

  NeverHaveIEverState copyWith({
    List<String>? deck,
    String? currentStatement,
    Map<PlayerId, int>? confessions,
    NeverHaveIEverPhase? phase,
  }) => NeverHaveIEverState(
    playerOrder: playerOrder,
    deck: deck ?? this.deck,
    currentStatement: currentStatement ?? this.currentStatement,
    confessions: confessions ?? this.confessions,
    phase: phase ?? this.phase,
  );

  int confessionsBy(PlayerId id) => confessions[id] ?? 0;

  int fingersLeft(PlayerId id) => kFingerLimit - confessionsBy(id);

  bool isOut(PlayerId id) => confessionsBy(id) >= kFingerLimit;

  /// Everyone who has run out of fingers. Usually one, but a single statement
  /// can knock out two people at once.
  List<PlayerId> get eliminated => playerOrder.where(isOut).toList();

  /// The lowest confession count at the table.
  int get cleanestCount => playerOrder
      .map(confessionsBy)
      .fold(kFingerLimit, (a, b) => b < a ? b : a);

  /// Everyone tied on the fewest confessions.
  List<PlayerId> get cleanest =>
      playerOrder.where((id) => confessionsBy(id) == cleanestCount).toList();
}

sealed class NeverHaveIEverMove {
  const NeverHaveIEverMove();
}

/// Record who owned up to the current statement, then draw the next one.
///
/// Sent as a set rather than one move per player because the group answers
/// simultaneously — that's what makes the game work socially, and modelling it
/// as a sequence of individual admissions would misrepresent it.
final class RecordConfessions extends NeverHaveIEverMove {
  final Set<PlayerId> confessors;
  const RecordConfessions(this.confessors);
}

/// Skip a statement nobody wants to answer, without it counting.
final class SkipStatement extends NeverHaveIEverMove {
  const SkipStatement();
}

final class EndGame extends NeverHaveIEverMove {
  const EndGame();
}

class NeverHaveIEverView {
  final NeverHaveIEverPhase phase;
  final String currentStatement;
  final Map<PlayerId, int> confessions;
  final List<PlayerId> eliminated;
  final int fingerLimit;
  final int statementsLeft;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final List<PlayerId>? cleanest;

  const NeverHaveIEverView({
    required this.phase,
    required this.currentStatement,
    required this.confessions,
    required this.eliminated,
    required this.fingerLimit,
    required this.statementsLeft,
    required this.totalPlayers,
    this.cleanest,
  });
}
