// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum MostLikelyToPhase {
  /// A prompt is on screen and votes are being collected.
  voting,

  /// This round's votes are tallied and on screen; waiting for "Next Prompt".
  roundResult,

  /// All rounds are done, or the deck ran out.
  gameOver,
}

/// The complete truth about a game.
///
/// Like Never Have I Ever, nothing here is secret — a "most likely to" vote is
/// pointless if it's hidden, since the entire game is the group looking at
/// each other and pointing. Every player's view is identical.
class MostLikelyToState {
  final List<PlayerId> playerOrder;

  /// Undrawn prompts, shuffled at deal.
  final List<String> deck;

  final String currentPrompt;

  /// 1-based. The round currently on screen (or, in [MostLikelyToPhase.gameOver],
  /// the last round played).
  final int roundNumber;

  /// Fixed match length. The game also ends early if the deck runs dry.
  final int roundLimit;

  /// Running total across the whole match. The engine keeps this itself
  /// (unlike most games here) because a match is many rounds of voting, and
  /// only the final tally is ever handed to the session via [roundScores].
  final Map<PlayerId, int> scores;

  final MostLikelyToPhase phase;

  /// Who voted for whom last round. Null before the first tally exists.
  final Map<PlayerId, PlayerId>? lastVotes;

  /// Everyone tied for the most votes last round. Null before the first
  /// tally exists.
  final List<PlayerId>? lastWinners;

  const MostLikelyToState({
    required this.playerOrder,
    required this.deck,
    required this.currentPrompt,
    required this.roundNumber,
    required this.roundLimit,
    required this.scores,
    required this.phase,
    this.lastVotes,
    this.lastWinners,
  });

  /// Ten rounds a match, same shape as a lot of card games here — long enough
  /// to matter, short enough that the deck (40+ prompts) never has to repeat.
  static const kRoundLimit = 10;

  MostLikelyToState copyWith({
    List<String>? deck,
    String? currentPrompt,
    int? roundNumber,
    Map<PlayerId, int>? scores,
    MostLikelyToPhase? phase,
    Map<PlayerId, PlayerId>? lastVotes,
    List<PlayerId>? lastWinners,
  }) => MostLikelyToState(
    playerOrder: playerOrder,
    deck: deck ?? this.deck,
    currentPrompt: currentPrompt ?? this.currentPrompt,
    roundNumber: roundNumber ?? this.roundNumber,
    roundLimit: roundLimit,
    scores: scores ?? this.scores,
    phase: phase ?? this.phase,
    lastVotes: lastVotes ?? this.lastVotes,
    lastWinners: lastWinners ?? this.lastWinners,
  );

  int scoreOf(PlayerId id) => scores[id] ?? 0;

  /// Tally of `lastVotes` — how many votes each player received. Empty before
  /// the first tally exists.
  Map<PlayerId, int> get lastVoteCounts {
    final counts = <PlayerId, int>{};
    final votes = lastVotes;
    if (votes == null) return counts;
    for (final votedFor in votes.values) {
      counts[votedFor] = (counts[votedFor] ?? 0) + 1;
    }
    return counts;
  }
}

sealed class MostLikelyToMove {
  const MostLikelyToMove();
}

/// Record everyone's vote for the current prompt, then tally it.
///
/// Sent as one map rather than one move per voter because — per the design
/// note in the screen — the device holder walks the group through voting one
/// at a time but the *engine* only ever hears the finished ballot. That keeps
/// mid-vote state (who has and hasn't voted yet) a UI concern, the same way
/// [never_have_i_ever] keeps mid-confession selection UI-only.
///
/// Every player must appear as a key — abstention isn't offered, because a
/// "most likely to" round with only half the table voting doesn't produce a
/// meaningful winner. A player may not vote for themselves.
final class RecordVotes extends MostLikelyToMove {
  final Map<PlayerId, PlayerId> votes;
  const RecordVotes(this.votes);
}

/// Skip a prompt nobody wants to vote on. Counts as a played round (it still
/// advances [MostLikelyToState.roundNumber] and can end the match) but scores
/// nobody — there's no way to "skip" a scored contest fairly.
final class SkipPrompt extends MostLikelyToMove {
  const SkipPrompt();
}

/// Move on from a tallied round to the next prompt, or to game over if the
/// match is out of rounds or prompts.
final class NextPrompt extends MostLikelyToMove {
  const NextPrompt();
}

final class EndGame extends MostLikelyToMove {
  const EndGame();
}

class MostLikelyToView {
  final MostLikelyToPhase phase;

  /// Null once the game is over.
  final String? currentPrompt;

  final int roundNumber;
  final int roundLimit;
  final Map<PlayerId, int> scores;
  final int promptsLeft;
  final int totalPlayers;

  // --- Only populated once a round has been tallied ---
  final Map<PlayerId, int>? lastVoteCounts;
  final List<PlayerId>? lastWinners;

  const MostLikelyToView({
    required this.phase,
    required this.currentPrompt,
    required this.roundNumber,
    required this.roundLimit,
    required this.scores,
    required this.promptsLeft,
    required this.totalPlayers,
    this.lastVoteCounts,
    this.lastWinners,
  });
}
