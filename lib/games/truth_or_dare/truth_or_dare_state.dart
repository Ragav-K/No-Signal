// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum TruthOrDarePhase {
  /// The player whose turn it is picks truth or dare.
  choosing,

  /// The prompt is on screen; they do it, then the group rules on it.
  prompt,

  result,
}

enum PromptKind { truth, dare }

/// The complete truth about a game.
///
/// Note this game has no secrets at all — every player's view is identical.
/// That is not a hole in architecture rule #3; it's the rule producing the
/// right answer for a game where nothing is hidden. The filtering still runs,
/// it just has nothing to remove.
class TruthOrDareState {
  final List<PlayerId> playerOrder;
  final int turnIndex;

  /// Undrawn prompts, shuffled at deal. Drawing takes from the front.
  ///
  /// Kept in state rather than reshuffling each time so that a prompt cannot
  /// repeat until the deck is exhausted — the fastest way to make a
  /// content-driven game feel cheap is to show the same dare twice in ten
  /// minutes.
  final List<String> truthDeck;
  final List<String> dareDeck;

  final PromptKind? currentKind;
  final String? currentPrompt;

  /// Completed challenges per player, split by kind so scoring can value a
  /// dare above a truth.
  final Map<PlayerId, int> truthsDone;
  final Map<PlayerId, int> daresDone;

  /// Chickened out per player. Tracked because it's funnier to see it on the
  /// results screen than to pretend it didn't happen.
  final Map<PlayerId, int> passed;

  final TruthOrDarePhase phase;

  const TruthOrDareState({
    required this.playerOrder,
    required this.turnIndex,
    required this.truthDeck,
    required this.dareDeck,
    required this.truthsDone,
    required this.daresDone,
    required this.passed,
    required this.phase,
    this.currentKind,
    this.currentPrompt,
  });

  TruthOrDareState copyWith({
    int? turnIndex,
    List<String>? truthDeck,
    List<String>? dareDeck,
    PromptKind? currentKind,
    String? currentPrompt,
    Map<PlayerId, int>? truthsDone,
    Map<PlayerId, int>? daresDone,
    Map<PlayerId, int>? passed,
    TruthOrDarePhase? phase,
    bool clearPrompt = false,
  }) => TruthOrDareState(
    playerOrder: playerOrder,
    turnIndex: turnIndex ?? this.turnIndex,
    truthDeck: truthDeck ?? this.truthDeck,
    dareDeck: dareDeck ?? this.dareDeck,
    currentKind: clearPrompt ? null : (currentKind ?? this.currentKind),
    currentPrompt: clearPrompt ? null : (currentPrompt ?? this.currentPrompt),
    truthsDone: truthsDone ?? this.truthsDone,
    daresDone: daresDone ?? this.daresDone,
    passed: passed ?? this.passed,
    phase: phase ?? this.phase,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex % playerOrder.length];

  int _sum(Map<PlayerId, int> m) => m.values.fold(0, (a, b) => a + b);

  int completedBy(PlayerId id) => (truthsDone[id] ?? 0) + (daresDone[id] ?? 0);

  int get totalChallenges => _sum(truthsDone) + _sum(daresDone) + _sum(passed);
}

sealed class TruthOrDareMove {
  const TruthOrDareMove();
}

final class ChoosePrompt extends TruthOrDareMove {
  final PromptKind kind;
  const ChoosePrompt(this.kind);
}

/// The group's verdict on whether they actually did it.
final class ResolvePrompt extends TruthOrDareMove {
  final bool completed;
  const ResolvePrompt({required this.completed});
}

/// This game has no natural end, so someone calls it.
final class EndGame extends TruthOrDareMove {
  const EndGame();
}

class TruthOrDareView {
  final TruthOrDarePhase phase;
  final PlayerId currentPlayer;
  final PromptKind? currentKind;
  final String? currentPrompt;
  final Map<PlayerId, int> truthsDone;
  final Map<PlayerId, int> daresDone;
  final Map<PlayerId, int> passed;
  final int truthsLeft;
  final int daresLeft;
  final int totalPlayers;

  const TruthOrDareView({
    required this.phase,
    required this.currentPlayer,
    required this.truthsDone,
    required this.daresDone,
    required this.passed,
    required this.truthsLeft,
    required this.daresLeft,
    required this.totalPlayers,
    this.currentKind,
    this.currentPrompt,
  });
}
