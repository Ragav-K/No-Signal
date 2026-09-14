// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum SpyfallPhase {
  /// Phone goes round; each player holds to see their location and role.
  reveal,

  /// Players question each other. The app shows who asks first and nothing
  /// else — the interrogation is entirely verbal.
  question,

  /// Phone goes round again; everyone accuses someone.
  vote,

  /// The spy was caught and gets one guess at the location. Only reached when
  /// the vote actually landed on the spy.
  spyGuess,

  result,
}

/// The complete truth about a round.
class SpyfallState {
  final List<PlayerId> playerOrder;
  final PlayerId spyId;

  /// Where everyone except the spy is.
  final String location;

  /// Role per non-spy player. The spy has no entry.
  final Map<PlayerId, String> roles;

  /// Every location on the board, so the spy has a menu to guess from and the
  /// table has something to reason about. Public information.
  final List<String> locationBoard;

  final int firstQuestionerIndex;
  final SpyfallPhase phase;
  final Set<PlayerId> revealed;
  final Map<PlayerId, PlayerId> votes;

  /// What the spy guessed, once they have. Null before that.
  final String? spyGuess;

  const SpyfallState({
    required this.playerOrder,
    required this.spyId,
    required this.location,
    required this.roles,
    required this.locationBoard,
    required this.firstQuestionerIndex,
    required this.phase,
    required this.revealed,
    required this.votes,
    this.spyGuess,
  });

  SpyfallState copyWith({
    SpyfallPhase? phase,
    Set<PlayerId>? revealed,
    Map<PlayerId, PlayerId>? votes,
    String? spyGuess,
  }) => SpyfallState(
    playerOrder: playerOrder,
    spyId: spyId,
    location: location,
    roles: roles,
    locationBoard: locationBoard,
    firstQuestionerIndex: firstQuestionerIndex,
    phase: phase ?? this.phase,
    revealed: revealed ?? this.revealed,
    votes: votes ?? this.votes,
    spyGuess: spyGuess ?? this.spyGuess,
  );

  bool isSpy(PlayerId id) => id == spyId;

  /// Null for the spy — they genuinely get nothing, which is the difference
  /// between this game and Imposter. The spy knows they're the spy from the
  /// first second and has to bluff from zero information.
  String? locationFor(PlayerId id) => isSpy(id) ? null : location;
  String? roleFor(PlayerId id) => isSpy(id) ? null : roles[id];

  List<PlayerId> get questionOrder => [
    ...playerOrder.sublist(firstQuestionerIndex),
    ...playerOrder.sublist(0, firstQuestionerIndex),
  ];

  bool get everyoneRevealed => revealed.length == playerOrder.length;
  bool get everyoneVoted => votes.length == playerOrder.length;

  Map<PlayerId, int> get voteTally {
    final tally = <PlayerId, int>{};
    for (final accused in votes.values) {
      tally[accused] = (tally[accused] ?? 0) + 1;
    }
    return tally;
  }

  /// Plurality winner, or null on a tie.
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

  bool get spyWasVotedOut => votedOut == spyId;

  /// Whether the spy's guess (if any) named the right place.
  bool get spyGuessedCorrectly => spyGuess != null && spyGuess == location;

  /// The spy wins unless the table both caught them *and* survived the guess.
  bool get spyWins => !spyWasVotedOut || spyGuessedCorrectly;
}

sealed class SpyfallMove {
  const SpyfallMove();
}

final class MarkRevealed extends SpyfallMove {
  final PlayerId playerId;
  const MarkRevealed(this.playerId);
}

/// Questioning is over; put it to a vote.
final class StartVoting extends SpyfallMove {
  const StartVoting();
}

final class CastVote extends SpyfallMove {
  final PlayerId voterId;
  final PlayerId accusedId;
  const CastVote({required this.voterId, required this.accusedId});
}

/// The caught spy's one shot at the location.
final class SubmitSpyGuess extends SpyfallMove {
  final String location;
  const SubmitSpyGuess(this.location);
}

/// What one player may know.
///
/// [yourLocation] and [yourRole] are null for the spy — not blanked by the UI,
/// but genuinely absent from the data the UI receives.
class SpyfallView {
  final SpyfallPhase phase;

  final bool youAreTheSpy;
  final String? yourLocation;
  final String? yourRole;

  /// Public. Everyone can see the board, including the spy.
  final List<String> locationBoard;

  final List<PlayerId> questionOrder;
  final bool youAskFirst;
  final bool youHaveRevealed;
  final bool youHaveVoted;

  final int revealedCount;
  final int votesCast;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final PlayerId? spyId;
  final PlayerId? votedOut;
  final String? actualLocation;
  final String? spyGuess;
  final bool? spyWasVotedOut;
  final bool? spyWins;
  final Map<PlayerId, int>? voteTally;

  const SpyfallView({
    required this.phase,
    required this.youAreTheSpy,
    required this.locationBoard,
    required this.questionOrder,
    required this.youAskFirst,
    required this.youHaveRevealed,
    required this.youHaveVoted,
    required this.revealedCount,
    required this.votesCast,
    required this.totalPlayers,
    this.yourLocation,
    this.yourRole,
    this.spyId,
    this.votedOut,
    this.actualLocation,
    this.spyGuess,
    this.spyWasVotedOut,
    this.spyWins,
    this.voteTally,
  });
}
