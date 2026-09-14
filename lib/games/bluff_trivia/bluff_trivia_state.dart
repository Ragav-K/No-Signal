// PURE DART. No Flutter imports.
import '../../content/bluff_trivia_questions.dart';
import '../../core/player.dart';

/// Where one question is in its lifecycle.
enum BluffTriviaPhase {
  /// Phone goes round; each player privately writes a fake answer.
  submitting,

  /// The real answer is mixed in with every fake and the group votes,
  /// phone going round again, on which one they think is true.
  voting,

  /// Who wrote what, who got fooled, and the points it earned.
  reveal,
}

/// The complete truth about a Bluff Trivia match. Only the engine and the
/// host hold this — see [BluffTriviaView] for what a player is shown.
///
/// Immutable, like every other engine's state. A "round" of this game is
/// really a run of several questions ([totalRounds] of them); the shell only
/// sees the match end once, at [BluffTriviaPhase.reveal] on the final
/// question, which is when [scores] becomes the value the session banks.
class BluffTriviaState {
  /// Roster order, as arranged on the players screen.
  final List<PlayerId> playerOrder;

  /// The seed the match was dealt with. Kept on the state (not just used
  /// once in [createInitialState]) because the voting-ballot shuffle for
  /// question 2 onward also needs to be deterministic and replayable.
  final int seed;

  /// The questions this match will ask, in play order. A prefix of the
  /// shuffled deck, length [totalRounds].
  final List<BluffTriviaQuestion> questions;

  /// How many questions this match runs for.
  final int totalRounds;

  /// 0-based index into [questions] for the question in play right now.
  final int round;

  final BluffTriviaPhase phase;

  /// This question's private submissions, player -> their fake answer.
  /// Secret from every other player until [phase] reaches voting, at which
  /// point they're shown mixed in with the real answer and no longer
  /// attributed to anyone until the reveal.
  final Map<PlayerId, String> fakeAnswers;

  /// The ballot for this question: every fake answer plus the real one,
  /// shuffled once when voting opens. Built once so every voter sees the
  /// options in the same order — otherwise "the third option" would mean
  /// something different to each player mid-vote.
  final List<String> ballot;

  /// This question's votes, voter -> the exact ballot text they chose.
  final Map<PlayerId, String> votes;

  /// Running total across every question played so far, including this one
  /// once it reaches [BluffTriviaPhase.reveal].
  final Map<PlayerId, int> scores;

  const BluffTriviaState({
    required this.playerOrder,
    required this.seed,
    required this.questions,
    required this.totalRounds,
    required this.round,
    required this.phase,
    required this.fakeAnswers,
    required this.ballot,
    required this.votes,
    required this.scores,
  });

  BluffTriviaState copyWith({
    int? round,
    BluffTriviaPhase? phase,
    Map<PlayerId, String>? fakeAnswers,
    List<String>? ballot,
    Map<PlayerId, String>? votes,
    Map<PlayerId, int>? scores,
  }) => BluffTriviaState(
    playerOrder: playerOrder,
    seed: seed,
    questions: questions,
    totalRounds: totalRounds,
    round: round ?? this.round,
    phase: phase ?? this.phase,
    fakeAnswers: fakeAnswers ?? this.fakeAnswers,
    ballot: ballot ?? this.ballot,
    votes: votes ?? this.votes,
    scores: scores ?? this.scores,
  );

  /// The question currently being played.
  BluffTriviaQuestion get currentQuestion => questions[round];

  /// The real answer for the current question. Never handed to a player's
  /// view before [BluffTriviaPhase.reveal] — see
  /// [BluffTriviaEngine.viewFor].
  String get realAnswer => currentQuestion.answer;

  bool get everyoneSubmitted => fakeAnswers.length == playerOrder.length;
  bool get everyoneVoted => votes.length == playerOrder.length;

  /// Whichever players wrote fewer characters than there are in the roster
  /// have not yet gone; used by the controller to pick who's up next.
  bool get isLastQuestion => round == totalRounds - 1;

  /// Who wrote [text], or null if [text] is the real answer.
  ///
  /// Only meaningful once fakes have been collected for this question —
  /// callers should not use this before [phase] reaches voting.
  PlayerId? authorOf(String text) {
    for (final entry in fakeAnswers.entries) {
      if (entry.value == text) return entry.key;
    }
    return null;
  }

  /// How many votes each ballot entry received.
  Map<String, int> get voteTally {
    final tally = <String, int>{};
    for (final chosen in votes.values) {
      tally[chosen] = (tally[chosen] ?? 0) + 1;
    }
    return tally;
  }

  /// This question's point changes, player -> points earned this question.
  ///
  /// Fibbage-style scoring, documented once here rather than scattered:
  ///
  ///  * **+2** to any player whose vote landed on the real answer.
  ///  * **+1** to a bluffer for every *other* player who voted for their fake
  ///    — i.e. every player they fooled. A bluffer never scores off their
  ///    own vote, because they can't vote for their own answer at all.
  ///
  /// There's no point for voting for a specific *wrong* fake beyond nothing —
  /// only the real answer and the fooling of others pay out, exactly like
  /// the game this is modelled on.
  Map<PlayerId, int> questionScores() {
    final delta = <PlayerId, int>{};
    for (final id in playerOrder) {
      delta[id] = 0;
    }

    for (final entry in votes.entries) {
      final voter = entry.key;
      final chosen = entry.value;
      if (chosen == realAnswer) {
        delta[voter] = (delta[voter] ?? 0) + 2;
        continue;
      }
      final bluffer = authorOf(chosen);
      if (bluffer != null) {
        delta[bluffer] = (delta[bluffer] ?? 0) + 1;
      }
    }

    return delta;
  }
}

/// Everything a player can do. Sealed, so the engine's switch is exhaustive.
sealed class BluffTriviaMove {
  const BluffTriviaMove();
}

/// A player's private fake answer for the current question.
final class SubmitFakeAnswer extends BluffTriviaMove {
  final PlayerId playerId;
  final String fakeAnswer;
  const SubmitFakeAnswer({required this.playerId, required this.fakeAnswer});
}

/// A player's vote for which ballot entry they think is the real answer.
final class CastVote extends BluffTriviaMove {
  final PlayerId playerId;
  final String chosenAnswer;
  const CastVote({required this.playerId, required this.chosenAnswer});
}

/// Move the group on from reveal to the next question, or finish the match
/// on the last one. A table control, not a personal move — see
/// [BluffTriviaEngine.authorityOf].
final class AdvanceQuestion extends BluffTriviaMove {
  const AdvanceQuestion();
}

/// What one player is allowed to know right now.
///
/// Architecture rule #3 in practice. [yourFakeAnswer] is the only fake answer
/// this type ever carries before the reveal — nobody else's, and not even
/// which of the ballot entries is real. The reveal-only fields stay null
/// until [phase] is [BluffTriviaPhase.reveal], so the same view type serves
/// every phase without a code path that could hand out the answer early.
class BluffTriviaView {
  final BluffTriviaPhase phase;
  final int round;
  final int totalRounds;
  final String question;

  final bool everyoneSubmitted;
  final bool everyoneVoted;
  final int submittedCount;
  final int votedCount;
  final int totalPlayers;

  /// This player's own fake answer for the current question, once they've
  /// submitted it. Nobody else's is ever included.
  final String? yourFakeAnswer;

  final bool youHaveVoted;

  /// The mixed ballot — fakes and the real answer, shuffled, unattributed.
  /// Populated from [BluffTriviaPhase.voting] onward.
  final List<String>? ballot;

  // --- Only populated once phase == reveal ---
  final String? realAnswer;

  /// ballot text -> author, or null for the real answer's entry.
  final Map<String, PlayerId?>? authors;
  final Map<String, int>? voteTally;
  final Map<PlayerId, String>? votes;
  final Map<PlayerId, int>? questionScores;
  final Map<PlayerId, int>? totalScores;

  const BluffTriviaView({
    required this.phase,
    required this.round,
    required this.totalRounds,
    required this.question,
    required this.everyoneSubmitted,
    required this.everyoneVoted,
    required this.submittedCount,
    required this.votedCount,
    required this.totalPlayers,
    this.yourFakeAnswer,
    this.youHaveVoted = false,
    this.ballot,
    this.realAnswer,
    this.authors,
    this.voteTally,
    this.votes,
    this.questionScores,
    this.totalScores,
  });
}
