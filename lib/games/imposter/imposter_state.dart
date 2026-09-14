// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// Where the round is.
enum ImposterPhase {
  /// Phone goes round; each player holds to see their word.
  reveal,

  /// Everyone gives a one-word or one-sentence clue, out loud, in turn order.
  /// The app shows the order and nothing else — the talking is the game.
  describe,

  /// Open argument, on a timer.
  discuss,

  /// Phone goes round again; each player votes privately.
  vote,

  /// Reveal who the imposter was and score.
  result,
}

/// The complete truth about a round. Only the engine and the host hold this.
///
/// Immutable — every transition builds a new one. Note there is no `Random`
/// field and no clock: given the same [ImposterState] and the same move, the
/// next state is always identical. That's what makes the round replayable and
/// what will let the host in Step 9 validate a client's move without
/// side effects.
class ImposterState {
  /// Roster order, as arranged on the players screen.
  final List<PlayerId> playerOrder;

  final PlayerId imposterId;

  /// What everyone except the imposter was given.
  final String realWord;

  /// What the imposter was given instead.
  final String decoyWord;

  /// Index into [playerOrder] of whoever speaks first.
  ///
  /// Chosen at random per round. If the first speaker were always the first
  /// player in the roster, the imposter would learn to volunteer late and
  /// crib from everyone else's clues — the position is a real advantage, so
  /// it has to move.
  final int firstClueGiverIndex;

  final ImposterPhase phase;

  /// Who has already held-to-reveal their word.
  final Set<PlayerId> revealed;

  /// voter -> accused.
  final Map<PlayerId, PlayerId> votes;

  const ImposterState({
    required this.playerOrder,
    required this.imposterId,
    required this.realWord,
    required this.decoyWord,
    required this.firstClueGiverIndex,
    required this.phase,
    required this.revealed,
    required this.votes,
  });

  ImposterState copyWith({
    ImposterPhase? phase,
    Set<PlayerId>? revealed,
    Map<PlayerId, PlayerId>? votes,
  }) => ImposterState(
    playerOrder: playerOrder,
    imposterId: imposterId,
    realWord: realWord,
    decoyWord: decoyWord,
    firstClueGiverIndex: firstClueGiverIndex,
    phase: phase ?? this.phase,
    revealed: revealed ?? this.revealed,
    votes: votes ?? this.votes,
  );

  /// The word a given player was dealt.
  ///
  /// Note that nobody is ever told whether their own word is the real one or
  /// the decoy — that uncertainty is the game. The imposter has to work out
  /// they're the imposter from how badly their clues land.
  String wordFor(PlayerId id) => id == imposterId ? decoyWord : realWord;

  /// Speaking order, rotated so the random first clue-giver leads.
  List<PlayerId> get clueOrder => [
    ...playerOrder.sublist(firstClueGiverIndex),
    ...playerOrder.sublist(0, firstClueGiverIndex),
  ];

  bool get everyoneRevealed => revealed.length == playerOrder.length;
  bool get everyoneVoted => votes.length == playerOrder.length;

  /// How many votes each accused player received.
  Map<PlayerId, int> get voteTally {
    final tally = <PlayerId, int>{};
    for (final accused in votes.values) {
      tally[accused] = (tally[accused] ?? 0) + 1;
    }
    return tally;
  }

  /// Who was voted out, or null on a tie.
  ///
  /// A tie means the table couldn't agree, which is a win for the imposter —
  /// they successfully spread the suspicion around.
  PlayerId? get votedOut {
    final tally = voteTally;
    if (tally.isEmpty) return null;

    var best = -1;
    PlayerId? leader;
    var tied = false;

    tally.forEach((id, count) {
      if (count > best) {
        best = count;
        leader = id;
        tied = false;
      } else if (count == best) {
        tied = true;
      }
    });

    return tied ? null : leader;
  }

  bool get imposterCaught => votedOut == imposterId;
}

/// Everything a player can do. Sealed, so the engine's switch is exhaustive.
sealed class ImposterMove {
  const ImposterMove();
}

/// "I've seen my word." Sent when a player finishes holding to reveal.
final class MarkRevealed extends ImposterMove {
  final PlayerId playerId;
  const MarkRevealed(this.playerId);
}

/// Clue-giving is done; open the floor.
final class StartDiscussion extends ImposterMove {
  const StartDiscussion();
}

/// Stop arguing, start voting.
final class StartVoting extends ImposterMove {
  const StartVoting();
}

final class CastVote extends ImposterMove {
  final PlayerId voterId;
  final PlayerId accusedId;
  const CastVote({required this.voterId, required this.accusedId});
}

/// What one player is allowed to know right now.
///
/// Architecture rule #3 in practice. Compare this with [ImposterState]: there
/// is no `imposterId` here, no `realWord`, no `decoyWord` — only *your* word,
/// and even then you aren't told whether it's the real one. The UI physically
/// cannot leak what it was never given.
///
/// The result fields stay null until the round is over, so the same view type
/// serves every phase without ever carrying the answer early.
class ImposterView {
  final ImposterPhase phase;

  /// The word this player was dealt. Real or decoy — they don't know which.
  final String yourWord;

  /// Speaking order by player id, first clue-giver first.
  final List<PlayerId> clueOrder;

  final bool youAreFirstClueGiver;
  final bool youHaveRevealed;
  final bool youHaveVoted;

  final int revealedCount;
  final int votesCast;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final PlayerId? imposterId;
  final PlayerId? votedOut;
  final String? realWord;
  final String? decoyWord;
  final bool? imposterCaught;
  final Map<PlayerId, int>? voteTally;

  const ImposterView({
    required this.phase,
    required this.yourWord,
    required this.clueOrder,
    required this.youAreFirstClueGiver,
    required this.youHaveRevealed,
    required this.youHaveVoted,
    required this.revealedCount,
    required this.votesCast,
    required this.totalPlayers,
    this.imposterId,
    this.votedOut,
    this.realWord,
    this.decoyWord,
    this.imposterCaught,
    this.voteTally,
  });
}
