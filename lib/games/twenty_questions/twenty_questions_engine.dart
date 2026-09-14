// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/secret_words.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'twenty_questions_state.dart';

/// The rules of 20 Questions.
class TwentyQuestionsEngine
    implements
        GameEngine<
          TwentyQuestionsState,
          TwentyQuestionsMove,
          TwentyQuestionsView
        > {
  const TwentyQuestionsEngine();

  /// One knower plus at least two people racing. With a single guesser there's
  /// no race, which is the whole point of this game as opposed to Who Am I? —
  /// so it needs one more player than its mirror.
  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => null;

  /// The first player to name it.
  static const kGuesserWin = 2;

  /// The knower, for surviving all twenty questions.
  static const kKnowerWin = 2;

  /// Longest custom secret the engine will accept.
  ///
  /// Not a UI concern: a client in Step 9 could send anything, and an
  /// unbounded string would be shown to the table and stored in the round.
  static const kMaxSecretLength = 60;

  @override
  TwentyQuestionsState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        '20 Questions needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final order = setup.players.map((p) => p.id).toList();

    final pool = secretWordsFor(
      categoryId: setup.categoryId,
      difficulty: _difficultyFrom(setup.difficulty),
    );

    return TwentyQuestionsState(
      playerOrder: order,
      knowerId: order[rng.nextInt(order.length)],
      secret: pool[rng.nextInt(pool.length)].text,
      isCustomSecret: false,
      questionsAsked: 0,
      phase: TwentyQuestionsPhase.reveal,
    );
  }

  static Difficulty? _difficultyFrom(String? raw) => switch (raw) {
    'easy' => Difficulty.easy,
    'medium' => Difficulty.medium,
    'hard' => Difficulty.hard,
    _ => null,
  };

  @override
  MoveOutcome<TwentyQuestionsState> applyMove(
    TwentyQuestionsState state,
    TwentyQuestionsMove move,
  ) {
    switch (move) {
      case SetOwnSecret(:final secret):
        if (state.phase != TwentyQuestionsPhase.reveal) {
          return const MoveRejected(
            'The secret can only be changed before the round starts',
          );
        }

        final trimmed = secret.trim();
        if (trimmed.isEmpty) {
          return const MoveRejected('A custom secret cannot be blank');
        }
        if (trimmed.length > kMaxSecretLength) {
          return const MoveRejected(
            'That secret is too long to fit on the screen',
          );
        }

        return MoveAccepted(
          state.copyWith(secret: trimmed, isCustomSecret: true),
        );

      case ConfirmSecret():
        if (state.phase != TwentyQuestionsPhase.reveal) {
          return const MoveRejected('The round has already started');
        }
        return MoveAccepted(state.copyWith(phase: TwentyQuestionsPhase.asking));

      case CountQuestion():
        if (state.phase != TwentyQuestionsPhase.asking) {
          return const MoveRejected('Questions are not being asked right now');
        }
        if (state.outOfQuestions) {
          // The ceiling is the game. Letting it drift to 21 would quietly
          // remove the only pressure the guessers are under.
          return const MoveRejected('All twenty questions have been used');
        }
        return MoveAccepted(
          state.copyWith(questionsAsked: state.questionsAsked + 1),
        );

      case UncountQuestion():
        if (state.phase != TwentyQuestionsPhase.asking) {
          return const MoveRejected('Questions are not being asked right now');
        }
        if (state.questionsAsked == 0) {
          return const MoveRejected('The counter is already at zero');
        }
        return MoveAccepted(
          state.copyWith(questionsAsked: state.questionsAsked - 1),
        );

      case DeclareWinner(:final winnerId):
        if (state.phase != TwentyQuestionsPhase.asking) {
          return const MoveRejected('The round is not in progress');
        }
        if (!state.playerOrder.contains(winnerId)) {
          return const MoveRejected('Unknown player');
        }
        if (winnerId == state.knowerId) {
          // The knower already knows the answer; awarding it to themselves
          // isn't a slip worth tolerating.
          return const MoveRejected('The knower cannot win their own round');
        }
        return MoveAccepted(
          state.copyWith(
            phase: TwentyQuestionsPhase.result,
            winnerId: winnerId,
          ),
        );

      case DeclareNobodyGuessed():
        if (state.phase != TwentyQuestionsPhase.asking) {
          return const MoveRejected('The round is not in progress');
        }
        return MoveAccepted(state.copyWith(phase: TwentyQuestionsPhase.result));
    }
  }

  @override
  TwentyQuestionsView viewFor(TwentyQuestionsState state, PlayerId viewer) {
    final isResult = state.phase == TwentyQuestionsPhase.result;

    return TwentyQuestionsView(
      phase: state.phase,
      youAreTheKnower: state.isKnower(viewer),

      // A guesser's view has no secret in it — including when the knower typed
      // their own. Free text changes nothing about the filtering.
      secret: state.secretFor(viewer),

      knowerId: state.knowerId,
      isCustomSecret: state.isCustomSecret,
      questionsAsked: state.questionsAsked,
      questionsRemaining: state.questionsRemaining,
      questionLimit: TwentyQuestionsState.kQuestionLimit,
      outOfQuestions: state.outOfQuestions,
      totalPlayers: state.playerOrder.length,

      revealedSecret: isResult ? state.secret : null,
      winnerId: isResult ? state.winnerId : null,
      nobodyGuessed: isResult ? state.nobodyGuessed : null,
    );
  }

  @override
  bool isComplete(TwentyQuestionsState state) =>
      state.phase == TwentyQuestionsPhase.result;

  @override
  Map<PlayerId, int> roundScores(TwentyQuestionsState state) {
    if (!isComplete(state)) return const {};

    final winner = state.winnerId;
    if (winner != null) return {winner: kGuesserWin};

    // Nobody got it — the knower held the line.
    return {state.knowerId: kKnowerWin};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(
    TwentyQuestionsState state,
    TwentyQuestionsMove move,
  ) => switch (move) {
    // Only the person who holds the secret sets or confirms it.
    SetOwnSecret() => AuthoredBy(state.knowerId),
    ConfirmSecret() => AuthoredBy(state.knowerId),
    // Counting questions and calling the result happen out loud.
    CountQuestion() => const HostOnly(),
    UncountQuestion() => const HostOnly(),
    DeclareWinner() => const HostOnly(),
    DeclareNobodyGuessed() => const HostOnly(),
  };

  @override
  Map<String, Object?> moveToJson(TwentyQuestionsMove move) => switch (move) {
    SetOwnSecret(:final secret) => {'type': 'setOwnSecret', 'secret': secret},
    ConfirmSecret() => {'type': 'confirmSecret'},
    CountQuestion() => {'type': 'countQuestion'},
    UncountQuestion() => {'type': 'uncountQuestion'},
    DeclareWinner(:final winnerId) => {
      'type': 'declareWinner',
      'winnerId': winnerId,
    },
    DeclareNobodyGuessed() => {'type': 'declareNobodyGuessed'},
  };

  @override
  TwentyQuestionsMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'setOwnSecret' => SetOwnSecret(json['secret']! as String),
        'confirmSecret' => const ConfirmSecret(),
        'countQuestion' => const CountQuestion(),
        'uncountQuestion' => const UncountQuestion(),
        'declareWinner' => DeclareWinner(json['winnerId']! as PlayerId),
        'declareNobodyGuessed' => const DeclareNobodyGuessed(),
        final unknown => throw ArgumentError(
          'Unknown 20 Questions move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(TwentyQuestionsView view) => {
    'phase': view.phase.name,
    'youAreTheKnower': view.youAreTheKnower,
    'secret': view.secret,
    'knowerId': view.knowerId,
    'isCustomSecret': view.isCustomSecret,
    'questionsAsked': view.questionsAsked,
    'questionsRemaining': view.questionsRemaining,
    'questionLimit': view.questionLimit,
    'outOfQuestions': view.outOfQuestions,
    'totalPlayers': view.totalPlayers,
    'revealedSecret': view.revealedSecret,
    'winnerId': view.winnerId,
    'nobodyGuessed': view.nobodyGuessed,
  };

  @override
  TwentyQuestionsView viewFromJson(Map<String, Object?> json) =>
      TwentyQuestionsView(
        phase: TwentyQuestionsPhase.values.byName(json['phase']! as String),
        youAreTheKnower: json['youAreTheKnower']! as bool,
        secret: json['secret'] as String?,
        knowerId: json['knowerId']! as PlayerId,
        isCustomSecret: json['isCustomSecret']! as bool,
        questionsAsked: json['questionsAsked']! as int,
        questionsRemaining: json['questionsRemaining']! as int,
        questionLimit: json['questionLimit']! as int,
        outOfQuestions: json['outOfQuestions']! as bool,
        totalPlayers: json['totalPlayers']! as int,
        revealedSecret: json['revealedSecret'] as String?,
        winnerId: json['winnerId'] as PlayerId?,
        nobodyGuessed: json['nobodyGuessed'] as bool?,
      );
}
