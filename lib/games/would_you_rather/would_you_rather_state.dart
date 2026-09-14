// PURE DART. No Flutter imports.
import '../../content/would_you_rather_prompts.dart';
import '../../core/player.dart';

enum WouldYouRatherPhase {
  /// A prompt is on screen; the group taps A or B simultaneously.
  voting,

  /// The split for the current prompt is visible.
  result,

  gameOver,
}

/// The complete truth about a game.
///
/// Like Never Have I Ever, nothing here is secret — everyone votes in the
/// open and the split is announced to the whole table. Every player's view
/// is identical.
class WouldYouRatherState {
  final List<PlayerId> playerOrder;

  /// Undrawn prompts, shuffled at deal.
  final List<WouldYouRatherPrompt> deck;

  final WouldYouRatherPrompt currentPrompt;

  /// This round's votes. `true` = option A, `false` = option B. A player
  /// missing from the map abstained — see [WouldYouRatherEngine] for why
  /// that is allowed rather than rejected.
  final Map<PlayerId, bool> votes;

  final int round;

  /// Fixed number of rounds before the game ends on its own, independent of
  /// whether the deck still has prompts left.
  final int roundLimit;

  /// Running "majority rules" score — see the engine doc comment for why
  /// this game scores at all.
  final Map<PlayerId, int> scores;

  final WouldYouRatherPhase phase;

  const WouldYouRatherState({
    required this.playerOrder,
    required this.deck,
    required this.currentPrompt,
    required this.votes,
    required this.round,
    required this.roundLimit,
    required this.scores,
    required this.phase,
  });

  WouldYouRatherState copyWith({
    List<WouldYouRatherPrompt>? deck,
    WouldYouRatherPrompt? currentPrompt,
    Map<PlayerId, bool>? votes,
    int? round,
    Map<PlayerId, int>? scores,
    WouldYouRatherPhase? phase,
  }) => WouldYouRatherState(
    playerOrder: playerOrder,
    deck: deck ?? this.deck,
    currentPrompt: currentPrompt ?? this.currentPrompt,
    votes: votes ?? this.votes,
    round: round ?? this.round,
    roundLimit: roundLimit,
    scores: scores ?? this.scores,
    phase: phase ?? this.phase,
  );

  int scoreOf(PlayerId id) => scores[id] ?? 0;

  /// Everyone who tapped option A.
  List<PlayerId> get votedA =>
      playerOrder.where((id) => votes[id] == true).toList();

  /// Everyone who tapped option B.
  List<PlayerId> get votedB =>
      playerOrder.where((id) => votes[id] == false).toList();

  /// Nobody voted, or nobody has voted yet this round.
  List<PlayerId> get abstained =>
      playerOrder.where((id) => !votes.containsKey(id)).toList();
}

sealed class WouldYouRatherMove {
  const WouldYouRatherMove();
}

/// Record the whole group's choice for the current prompt in one go.
///
/// Sent as a map rather than one move per player because the group votes
/// simultaneously — that simultaneity (nobody swayed by seeing others'
/// answers first) is the point of the game. [choices] maps a player to
/// `true` for option A, `false` for option B. A player missing from the map
/// abstains; see the engine for how abstentions are handled.
final class RecordVotes extends WouldYouRatherMove {
  final Map<PlayerId, bool> choices;
  const RecordVotes(this.choices);
}

/// Move on from the revealed split to the next prompt.
final class NextPrompt extends WouldYouRatherMove {
  const NextPrompt();
}

/// Skip a prompt nobody wants to answer, without it counting as a round.
final class SkipPrompt extends WouldYouRatherMove {
  const SkipPrompt();
}

final class EndGame extends WouldYouRatherMove {
  const EndGame();
}

class WouldYouRatherView {
  final WouldYouRatherPhase phase;
  final WouldYouRatherPrompt currentPrompt;
  final Map<PlayerId, bool> votes;
  final int round;
  final int roundLimit;
  final int promptsLeft;
  final Map<PlayerId, int> scores;
  final int totalPlayers;

  // --- Only populated once phase == result (or gameOver) ---
  final int? countA;
  final int? countB;
  final List<PlayerId>? majority;

  const WouldYouRatherView({
    required this.phase,
    required this.currentPrompt,
    required this.votes,
    required this.round,
    required this.roundLimit,
    required this.promptsLeft,
    required this.scores,
    required this.totalPlayers,
    this.countA,
    this.countB,
    this.majority,
  });
}
