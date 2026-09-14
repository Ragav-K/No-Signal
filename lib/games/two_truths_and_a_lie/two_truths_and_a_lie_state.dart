// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// Where the round is.
enum TwoTruthsPhase {
  /// The current author holds the phone privately and writes three
  /// statements, marking one as the lie.
  authoring,

  /// The phone is now shown to the whole table. Every player except the
  /// author taps the statement they think is the lie, one at a time.
  voting,

  /// The lie is revealed and this turn's points are shown.
  reveal,
}

/// One player's submitted round: three statements and which is false.
class Statements {
  final PlayerId authorId;
  final List<String> texts;

  /// Index into [texts] of the false statement. Never exposed through a view
  /// before [TwoTruthsPhase.reveal] — see [TwoTruthsAndALieState.copyWith]'s
  /// callers and `viewFor` in the engine.
  final int lieIndex;

  const Statements({
    required this.authorId,
    required this.texts,
    required this.lieIndex,
  });

  Map<String, Object?> toJson() => {
    'authorId': authorId,
    'texts': texts,
    'lieIndex': lieIndex,
  };

  factory Statements.fromJson(Map<String, Object?> json) => Statements(
    authorId: json['authorId']! as PlayerId,
    texts: (json['texts']! as List).cast<String>(),
    lieIndex: json['lieIndex']! as int,
  );
}

/// The complete truth about the game. Only the engine and the host hold this.
///
/// Immutable — every transition builds a new one. There is no `Random` field
/// and no clock, so replaying the same moves against the same starting state
/// always lands on the same result.
///
/// Design choice: everyone gets exactly one turn as author, in roster order.
/// The game ends once the last player's turn has been scored — there is no
/// "second round". This keeps a single game short enough for a table of ten
/// and keeps `roundScores` a simple running total the session can trust once
/// [TwoTruthsAndALieState.gameOver] is true.
class TwoTruthsAndALieState {
  /// Roster order. Also turn order for authoring.
  final List<PlayerId> playerOrder;

  /// Index into [playerOrder] of whoever is authoring (or just authored,
  /// during voting/reveal) this turn.
  final int authorIndex;

  final TwoTruthsPhase phase;

  /// This turn's three statements, once submitted. Null only while
  /// [phase] is [TwoTruthsPhase.authoring] and nobody has submitted yet.
  final Statements? current;

  /// This turn's votes so far: voter -> guessed lie index.
  final Map<PlayerId, int> votes;

  /// Running score across the whole game, accumulated turn by turn.
  final Map<PlayerId, int> totalScores;

  /// Player ids who have already had their authoring turn.
  final Set<PlayerId> playersWhoHaveAuthored;

  const TwoTruthsAndALieState({
    required this.playerOrder,
    required this.authorIndex,
    required this.phase,
    required this.current,
    required this.votes,
    required this.totalScores,
    required this.playersWhoHaveAuthored,
  });

  TwoTruthsAndALieState copyWith({
    int? authorIndex,
    TwoTruthsPhase? phase,
    Statements? current,
    bool clearCurrent = false,
    Map<PlayerId, int>? votes,
    Map<PlayerId, int>? totalScores,
    Set<PlayerId>? playersWhoHaveAuthored,
  }) => TwoTruthsAndALieState(
    playerOrder: playerOrder,
    authorIndex: authorIndex ?? this.authorIndex,
    phase: phase ?? this.phase,
    current: clearCurrent ? null : (current ?? this.current),
    votes: votes ?? this.votes,
    totalScores: totalScores ?? this.totalScores,
    playersWhoHaveAuthored:
        playersWhoHaveAuthored ?? this.playersWhoHaveAuthored,
  );

  PlayerId get authorId => playerOrder[authorIndex];

  /// Everyone except the current author gets to vote.
  List<PlayerId> get voters =>
      playerOrder.where((id) => id != authorId).toList();

  bool get everyoneVoted => votes.length == voters.length;

  /// True once every player has taken their one authoring turn and the last
  /// turn has been scored (i.e. we're sitting in that turn's reveal).
  bool get gameOver =>
      playersWhoHaveAuthored.length == playerOrder.length &&
      phase == TwoTruthsPhase.reveal;

  /// How many voters were fooled by the current turn's lie, this turn only.
  int get foolCountThisTurn {
    if (current == null) return 0;
    return votes.values.where((guess) => guess != current!.lieIndex).length;
  }

  /// How many voters correctly spotted the lie, this turn only.
  int get correctCountThisTurn {
    if (current == null) return 0;
    return votes.values.where((guess) => guess == current!.lieIndex).length;
  }
}

/// Everything a player can do. Sealed, so the engine's switch is exhaustive.
sealed class TwoTruthsMove {
  const TwoTruthsMove();
}

/// The author submits their three statements, marking which is the lie.
final class SubmitStatements extends TwoTruthsMove {
  final PlayerId playerId;
  final List<String> threeStatements;
  final int lieIndex;

  const SubmitStatements({
    required this.playerId,
    required this.threeStatements,
    required this.lieIndex,
  });
}

/// One other player's guess at which statement is the lie.
final class CastVote extends TwoTruthsMove {
  final PlayerId playerId;
  final int guessedLieIndex;

  const CastVote({required this.playerId, required this.guessedLieIndex});
}

/// Reveal is over; move on to the next author's turn (or end the game).
final class AdvanceTurn extends TwoTruthsMove {
  const AdvanceTurn();
}

/// What one player is allowed to know right now.
///
/// Architecture rule #3 in practice: [lieIndex] stays null for every viewer,
/// including the author's own guessers, until [phase] is
/// [TwoTruthsPhase.reveal]. The author, however, can always see their own
/// submission (their own three statements and which one they wrote as the
/// lie) — they wrote it, so there's nothing to hide from them.
class TwoTruthsAndALieView {
  final TwoTruthsPhase phase;
  final PlayerId authorId;
  final bool youAreAuthor;

  /// This turn's three statements, visible once authored (during voting and
  /// reveal). Null during authoring before submission.
  final List<String>? statements;

  final bool youHaveVoted;
  final int votesCast;
  final int totalVoters;

  /// Only set for the author's own view before reveal — lets the author see
  /// what they submitted without ever telling anyone else.
  final int? yourLieIndex;

  // --- Only populated once phase == reveal ---
  final int? lieIndex;
  final Map<PlayerId, int>? votes;
  final int? correctCount;
  final int? foolCount;
  final bool? gameOver;
  final Map<PlayerId, int>? totalScores;

  const TwoTruthsAndALieView({
    required this.phase,
    required this.authorId,
    required this.youAreAuthor,
    required this.statements,
    required this.youHaveVoted,
    required this.votesCast,
    required this.totalVoters,
    this.yourLieIndex,
    this.lieIndex,
    this.votes,
    this.correctCount,
    this.foolCount,
    this.gameOver,
    this.totalScores,
  });
}
