// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum ScattergoriesPhase {
  /// Players take turns privately filling in their answer sheet.
  writing,

  /// Everyone's answers for this round are visible, duplicates struck out.
  reviewing,

  /// All three rounds are done. Final scores are final.
  done,
}

/// The complete truth about a Scattergories match.
///
/// A match runs several rounds (see [ScattergoriesEngine.kTotalRounds])
/// inside a single state — unlike most of this app's other games, where one
/// engine session *is* one round. That is why [scores] (cumulative) and
/// [lastRoundScores] (just the round that finished) are both here: the
/// screen needs the delta to hand to `SessionController.applyRoundScores`
/// after *each* round, not just once at the very end. See the engine's
/// doc comment on `roundScores` for the full reasoning.
class ScattergoriesState {
  final List<PlayerId> playerOrder;

  /// The seed the whole match was dealt from. Kept so [ScattergoriesEngine]
  /// can deterministically deal round 2 and round 3 from `seed + round`
  /// without threading a fresh `Random` through the state.
  final int seed;

  final int round;

  final String letter;
  final List<String> categories;

  /// This round's answers, keyed by player. Only players who have submitted
  /// appear here — see [ScattergoriesEngine.viewFor] for why nobody else's
  /// answers are visible until [phase] is [ScattergoriesPhase.reviewing].
  final Map<PlayerId, List<String>> answers;

  final ScattergoriesPhase phase;

  /// Whose turn it is to write, during [ScattergoriesPhase.writing].
  final PlayerId currentWriter;

  /// Points scored in the round that just finished. Empty until the first
  /// round has been scored. Reset to the new round's tally each time a round
  /// is scored — it is a delta, not a running total.
  final Map<PlayerId, int> lastRoundScores;

  /// Running total across every round scored so far. Purely for display
  /// (the final scoreboard); the session itself keeps its own running total
  /// built by summing the deltas this engine hands it round by round.
  final Map<PlayerId, int> scores;

  const ScattergoriesState({
    required this.playerOrder,
    required this.seed,
    required this.round,
    required this.letter,
    required this.categories,
    required this.answers,
    required this.phase,
    required this.currentWriter,
    required this.lastRoundScores,
    required this.scores,
  });

  ScattergoriesState copyWith({
    int? round,
    String? letter,
    List<String>? categories,
    Map<PlayerId, List<String>>? answers,
    ScattergoriesPhase? phase,
    PlayerId? currentWriter,
    Map<PlayerId, int>? lastRoundScores,
    Map<PlayerId, int>? scores,
  }) => ScattergoriesState(
    playerOrder: playerOrder,
    seed: seed,
    round: round ?? this.round,
    letter: letter ?? this.letter,
    categories: categories ?? this.categories,
    answers: answers ?? this.answers,
    phase: phase ?? this.phase,
    currentWriter: currentWriter ?? this.currentWriter,
    lastRoundScores: lastRoundScores ?? this.lastRoundScores,
    scores: scores ?? this.scores,
  );

  /// Index of [currentWriter] within [playerOrder], or -1 once everyone in
  /// this round has already submitted.
  int get currentWriterIndex => playerOrder.indexOf(currentWriter);

  bool get everyoneHasSubmitted => answers.length == playerOrder.length;
}

sealed class ScattergoriesMove {
  const ScattergoriesMove();
}

/// One player hands in their filled (or partially filled) sheet for the
/// round. Blank slots are fine — they simply score zero.
final class SubmitAnswers extends ScattergoriesMove {
  final PlayerId playerId;
  final List<String> answers;
  const SubmitAnswers(this.playerId, this.answers);
}

/// Table control: move from reviewing this round to the next one, or to the
/// final scoreboard after the last round. Nobody "owns" this the way a
/// writer owns their own sheet, so it is host-only like the other games'
/// table controls (see `bomb_pass`'s `BlameHolder`).
final class NextRound extends ScattergoriesMove {
  const NextRound();
}

/// One player's filtered view of the match.
class ScattergoriesView {
  final ScattergoriesPhase phase;
  final int round;
  final int totalRounds;
  final String letter;
  final List<String> categories;
  final PlayerId currentWriter;
  final int totalPlayers;
  final int submittedCount;

  /// **Null until [phase] is [ScattergoriesPhase.reviewing] or later.**
  ///
  /// Architecture rule #3: nobody's answers, including your own reflected
  /// back at you, are visible mid-round through this view. The writer's
  /// screen gets their in-progress sheet from its own local text fields, not
  /// from here — the engine never needs to echo it back.
  final Map<PlayerId, List<String>>? answers;

  final Map<PlayerId, int> lastRoundScores;
  final Map<PlayerId, int> scores;

  const ScattergoriesView({
    required this.phase,
    required this.round,
    required this.totalRounds,
    required this.letter,
    required this.categories,
    required this.currentWriter,
    required this.totalPlayers,
    required this.submittedCount,
    required this.lastRoundScores,
    required this.scores,
    this.answers,
  });
}
