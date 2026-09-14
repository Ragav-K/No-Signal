// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/bluff_trivia_questions.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'bluff_trivia_state.dart';

/// The rules of Bluff Trivia — a Fibbage-style bluffing game.
///
/// No widgets, no storage, no idea whether a move arrived from a tap or a
/// Bluetooth packet. Everything here is a pure function.
///
/// One match runs [kTotalRounds] questions (or the whole deck, if it's
/// shorter). Each question goes: everyone privately writes a fake answer ->
/// the real answer is mixed in and the group votes on which one is true ->
/// scores are revealed -> on to the next question, or the match ends.
class BluffTriviaEngine
    implements GameEngine<BluffTriviaState, BluffTriviaMove, BluffTriviaView> {
  const BluffTriviaEngine();

  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => 10;

  /// How many questions a match runs for, deck permitting.
  static const kTotalRounds = 7;

  /// Points for a vote that lands on the real answer.
  static const kRealAnswerPoints = 2;

  /// Points a bluffer earns per player fooled by their fake answer.
  static const kFooledVoterPoints = 1;

  @override
  BluffTriviaState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Bluff Trivia needs at least $minPlayers players, got '
        '${setup.playerCount}',
      );
    }

    // Every random choice in the match comes from this one seeded generator,
    // and the seed is kept on the state so later questions' ballot shuffles
    // stay reproducible too. See the note on GameSetup.seed.
    final rng = Random(setup.seed);

    final deck = [...kBluffTriviaQuestions]..shuffle(rng);
    final rounds = min(kTotalRounds, deck.length);
    final questions = deck.sublist(0, rounds);

    final order = setup.players.map((p) => p.id).toList();

    return BluffTriviaState(
      playerOrder: order,
      seed: setup.seed,
      questions: questions,
      totalRounds: rounds,
      round: 0,
      phase: BluffTriviaPhase.submitting,
      fakeAnswers: const {},
      ballot: const [],
      votes: const {},
      scores: {for (final id in order) id: 0},
    );
  }

  @override
  MoveOutcome<BluffTriviaState> applyMove(
    BluffTriviaState state,
    BluffTriviaMove move,
  ) {
    switch (move) {
      case SubmitFakeAnswer(:final playerId, :final fakeAnswer):
        if (state.phase != BluffTriviaPhase.submitting) {
          return const MoveRejected('Not taking fake answers right now');
        }
        if (!state.playerOrder.contains(playerId)) {
          return const MoveRejected('Unknown player');
        }
        if (state.fakeAnswers.containsKey(playerId)) {
          return const MoveRejected('You have already submitted an answer');
        }

        final trimmed = fakeAnswer.trim();
        if (trimmed.isEmpty) {
          return const MoveRejected('Answer cannot be blank');
        }

        // A fake that exactly matches the real answer would give the game
        // away the instant the ballot appears, so it's rejected outright and
        // the player is asked to write something else — silently dropping it
        // would leave them one answer short with no way to tell why.
        if (trimmed.toLowerCase() == state.realAnswer.trim().toLowerCase()) {
          return const MoveRejected(
            'That is the real answer — write something else',
          );
        }

        // Two identical fakes on the same ballot would make a vote for that
        // text ambiguous between two bluffers, so the second submission of
        // the same text (case-insensitive) is asked to differ instead.
        final alreadyUsed = state.fakeAnswers.values.any(
          (existing) => existing.trim().toLowerCase() == trimmed.toLowerCase(),
        );
        if (alreadyUsed) {
          return const MoveRejected(
            'Someone already wrote that — try a different answer',
          );
        }

        final fakeAnswers = {...state.fakeAnswers, playerId: trimmed};
        final allIn = fakeAnswers.length == state.playerOrder.length;

        return MoveAccepted(
          state.copyWith(
            fakeAnswers: fakeAnswers,
            phase: allIn ? BluffTriviaPhase.voting : BluffTriviaPhase.submitting,
            ballot: allIn ? _buildBallot(state, fakeAnswers) : state.ballot,
          ),
        );

      case CastVote(:final playerId, :final chosenAnswer):
        if (state.phase != BluffTriviaPhase.voting) {
          return const MoveRejected('Not voting right now');
        }
        if (!state.playerOrder.contains(playerId)) {
          return const MoveRejected('Unknown player');
        }
        if (state.votes.containsKey(playerId)) {
          return const MoveRejected('You have already voted');
        }
        if (!state.ballot.contains(chosenAnswer)) {
          return const MoveRejected('That answer is not on the ballot');
        }
        if (state.fakeAnswers[playerId] == chosenAnswer) {
          return const MoveRejected('You cannot vote for your own answer');
        }

        final votes = {...state.votes, playerId: chosenAnswer};
        final allIn = votes.length == state.playerOrder.length;

        if (!allIn) {
          return MoveAccepted(state.copyWith(votes: votes));
        }

        // Everyone's in: bank this question's points into the running total
        // and open the reveal.
        final delta = state.copyWith(votes: votes).questionScores();
        final scores = {...state.scores};
        delta.forEach((id, points) {
          scores[id] = (scores[id] ?? 0) + points;
        });

        return MoveAccepted(
          state.copyWith(
            votes: votes,
            scores: scores,
            phase: BluffTriviaPhase.reveal,
          ),
        );

      case AdvanceQuestion():
        if (state.phase != BluffTriviaPhase.reveal) {
          return const MoveRejected('The reveal is not finished yet');
        }
        if (state.isLastQuestion) {
          return const MoveRejected('That was the last question');
        }

        return MoveAccepted(
          state.copyWith(
            round: state.round + 1,
            phase: BluffTriviaPhase.submitting,
            fakeAnswers: const {},
            ballot: const [],
            votes: const {},
          ),
        );
    }
  }

  /// The real answer mixed in with every fake, shuffled once so every voter
  /// this question sees the same order.
  ///
  /// The shuffle is seeded from the match seed plus the round index rather
  /// than from a fresh unseeded `Random()`, so the ballot order is part of
  /// the reproducible deal, same as [createInitialState]'s deck shuffle.
  List<String> _buildBallot(
    BluffTriviaState state,
    Map<PlayerId, String> fakeAnswers,
  ) {
    final rng = Random(state.seed ^ (state.round * 7919 + 13));
    final options = [...fakeAnswers.values, state.realAnswer];
    options.shuffle(rng);
    return options;
  }

  @override
  BluffTriviaView viewFor(BluffTriviaState state, PlayerId viewer) {
    final isReveal = state.phase == BluffTriviaPhase.reveal;

    return BluffTriviaView(
      phase: state.phase,
      round: state.round,
      totalRounds: state.totalRounds,
      question: state.currentQuestion.question,
      everyoneSubmitted: state.everyoneSubmitted,
      everyoneVoted: state.everyoneVoted,
      submittedCount: state.fakeAnswers.length,
      votedCount: state.votes.length,
      totalPlayers: state.playerOrder.length,

      // Your own fake answer only — never anyone else's, and never before
      // you've submitted it yourself.
      yourFakeAnswer: state.fakeAnswers[viewer],
      youHaveVoted: state.votes.containsKey(viewer),

      // The ballot is public the moment voting opens — that's the point —
      // but it carries no attribution until the reveal.
      ballot: state.phase == BluffTriviaPhase.submitting ? null : state.ballot,

      // Everything below stays null for *everyone*, including whoever is
      // holding the phone, until the round has actually reached reveal.
      // There is no privileged viewer.
      realAnswer: isReveal ? state.realAnswer : null,
      authors: isReveal
          ? {for (final text in state.ballot) text: state.authorOf(text)}
          : null,
      voteTally: isReveal ? state.voteTally : null,
      votes: isReveal ? state.votes : null,
      questionScores: isReveal ? state.questionScores() : null,
      totalScores: isReveal ? state.scores : null,
    );
  }

  @override
  bool isComplete(BluffTriviaState state) =>
      state.phase == BluffTriviaPhase.reveal && state.isLastQuestion;

  @override
  Map<PlayerId, int> roundScores(BluffTriviaState state) {
    if (!isComplete(state)) return const {};
    return state.scores;
  }

  @override
  MoveAuthority authorityOf(BluffTriviaState state, BluffTriviaMove move) =>
      switch (move) {
        // Both name their own sender, and both are worth forging: submitting
        // a fake in someone else's name plants words in their mouth, and
        // casting someone else's vote steals it outright.
        SubmitFakeAnswer(:final playerId) => AuthoredBy(playerId),
        CastVote(:final playerId) => AuthoredBy(playerId),
        // A table control — moving on from the reveal — rather than a
        // personal move. On a passed phone this is everybody; over the radio
        // it's the host, and a client that tried to rush the reveal would be
        // refused.
        AdvanceQuestion() => const HostOnly(),
      };

  // --- Serialisation. Unused until Step 8; kept honest by a round-trip test. ---

  @override
  Map<String, Object?> moveToJson(BluffTriviaMove move) => switch (move) {
    SubmitFakeAnswer(:final playerId, :final fakeAnswer) => {
      'type': 'submitFakeAnswer',
      'playerId': playerId,
      'fakeAnswer': fakeAnswer,
    },
    CastVote(:final playerId, :final chosenAnswer) => {
      'type': 'castVote',
      'playerId': playerId,
      'chosenAnswer': chosenAnswer,
    },
    AdvanceQuestion() => {'type': 'advanceQuestion'},
  };

  @override
  BluffTriviaMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'submitFakeAnswer' => SubmitFakeAnswer(
          playerId: json['playerId']! as PlayerId,
          fakeAnswer: json['fakeAnswer']! as String,
        ),
        'castVote' => CastVote(
          playerId: json['playerId']! as PlayerId,
          chosenAnswer: json['chosenAnswer']! as String,
        ),
        'advanceQuestion' => const AdvanceQuestion(),
        final unknown => throw ArgumentError(
          'Unknown Bluff Trivia move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(BluffTriviaView view) => {
    'phase': view.phase.name,
    'round': view.round,
    'totalRounds': view.totalRounds,
    'question': view.question,
    'everyoneSubmitted': view.everyoneSubmitted,
    'everyoneVoted': view.everyoneVoted,
    'submittedCount': view.submittedCount,
    'votedCount': view.votedCount,
    'totalPlayers': view.totalPlayers,
    'yourFakeAnswer': view.yourFakeAnswer,
    'youHaveVoted': view.youHaveVoted,
    'ballot': view.ballot,
    'realAnswer': view.realAnswer,
    'authors': view.authors,
    'voteTally': view.voteTally,
    'votes': view.votes,
    'questionScores': view.questionScores,
    'totalScores': view.totalScores,
  };

  @override
  BluffTriviaView viewFromJson(Map<String, Object?> json) => BluffTriviaView(
    phase: BluffTriviaPhase.values.byName(json['phase']! as String),
    round: json['round']! as int,
    totalRounds: json['totalRounds']! as int,
    question: json['question']! as String,
    everyoneSubmitted: json['everyoneSubmitted']! as bool,
    everyoneVoted: json['everyoneVoted']! as bool,
    submittedCount: json['submittedCount']! as int,
    votedCount: json['votedCount']! as int,
    totalPlayers: json['totalPlayers']! as int,
    yourFakeAnswer: json['yourFakeAnswer'] as String?,
    youHaveVoted: json['youHaveVoted']! as bool,
    ballot: (json['ballot'] as List?)?.cast<String>(),
    realAnswer: json['realAnswer'] as String?,
    authors: (json['authors'] as Map?)?.cast<String, PlayerId?>(),
    voteTally: (json['voteTally'] as Map?)?.cast<String, int>(),
    votes: (json['votes'] as Map?)?.cast<PlayerId, String>(),
    questionScores: (json['questionScores'] as Map?)?.cast<PlayerId, int>(),
    totalScores: (json['totalScores'] as Map?)?.cast<PlayerId, int>(),
  );
}
