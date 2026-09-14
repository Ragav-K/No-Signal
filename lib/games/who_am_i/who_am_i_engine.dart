// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/secret_words.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'who_am_i_state.dart';

/// The rules of Who Am I?
///
/// The smallest engine so far, on purpose. The app tracks a counter and holds a
/// secret; the group does everything else out loud.
class WhoAmIEngine implements GameEngine<WhoAmIState, WhoAmIMove, WhoAmIView> {
  const WhoAmIEngine();

  /// Two is genuinely enough: one guesser, one person who knows and answers.
  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => null;

  /// The guesser, for getting there.
  static const kGuesserWin = 2;

  /// Each knower, when the guesser gives up.
  static const kKnowerWin = 1;

  @override
  WhoAmIState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Who Am I? needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final order = setup.players.map((p) => p.id).toList();

    final pool = secretWordsFor(
      categoryId: setup.categoryId,
      difficulty: _difficultyFrom(setup.difficulty),
    );

    return WhoAmIState(
      playerOrder: order,
      guesserId: order[rng.nextInt(order.length)],
      secret: pool[rng.nextInt(pool.length)].text,
      questionsAsked: 0,
      phase: WhoAmIPhase.reveal,
      secretSeen: false,
    );
  }

  static Difficulty? _difficultyFrom(String? raw) => switch (raw) {
    'easy' => Difficulty.easy,
    'medium' => Difficulty.medium,
    'hard' => Difficulty.hard,
    _ => null,
  };

  @override
  MoveOutcome<WhoAmIState> applyMove(WhoAmIState state, WhoAmIMove move) {
    switch (move) {
      case ConfirmSecretSeen():
        if (state.phase != WhoAmIPhase.reveal) {
          return const MoveRejected('The secret is not being shown right now');
        }
        return MoveAccepted(
          state.copyWith(secretSeen: true, phase: WhoAmIPhase.asking),
        );

      case CountQuestion():
        if (state.phase != WhoAmIPhase.asking) {
          return const MoveRejected('Questions are not being asked right now');
        }
        return MoveAccepted(
          state.copyWith(questionsAsked: state.questionsAsked + 1),
        );

      case UncountQuestion():
        if (state.phase != WhoAmIPhase.asking) {
          return const MoveRejected('Questions are not being asked right now');
        }
        if (state.questionsAsked == 0) {
          return const MoveRejected('The counter is already at zero');
        }
        return MoveAccepted(
          state.copyWith(questionsAsked: state.questionsAsked - 1),
        );

      case FinishRound(:final guesserWon):
        if (state.phase != WhoAmIPhase.asking) {
          return const MoveRejected('The round is not in progress');
        }
        return MoveAccepted(
          state.copyWith(phase: WhoAmIPhase.result, guesserWon: guesserWon),
        );
    }
  }

  @override
  WhoAmIView viewFor(WhoAmIState state, PlayerId viewer) {
    final isResult = state.phase == WhoAmIPhase.result;

    return WhoAmIView(
      phase: state.phase,
      youAreTheGuesser: state.isGuesser(viewer),

      // The guesser's view simply has no secret in it. There is nothing for
      // the UI to accidentally render, and in Step 9 nothing for the radio to
      // accidentally transmit.
      secret: state.secretFor(viewer),

      guesserId: state.guesserId,
      questionsAsked: state.questionsAsked,
      secretSeen: state.secretSeen,
      totalPlayers: state.playerOrder.length,

      revealedSecret: isResult ? state.secret : null,
      guesserWon: isResult ? state.guesserWon : null,
    );
  }

  @override
  bool isComplete(WhoAmIState state) => state.phase == WhoAmIPhase.result;

  @override
  Map<PlayerId, int> roundScores(WhoAmIState state) {
    if (!isComplete(state)) return const {};

    if (state.guesserWon == true) {
      return {state.guesserId: kGuesserWin};
    }

    return {for (final id in state.knowers) id: kKnowerWin};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(WhoAmIState state, WhoAmIMove move) =>
      switch (move) {
        // The guesser is the one person who must not touch the phone; every
        // move here is made by somebody else in the room, on the shared
        // device. None of them is personal.
        ConfirmSecretSeen() => const HostOnly(),
        CountQuestion() => const HostOnly(),
        UncountQuestion() => const HostOnly(),
        FinishRound() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(WhoAmIMove move) => switch (move) {
    ConfirmSecretSeen() => {'type': 'confirmSecretSeen'},
    CountQuestion() => {'type': 'countQuestion'},
    UncountQuestion() => {'type': 'uncountQuestion'},
    FinishRound(:final guesserWon) => {
      'type': 'finishRound',
      'guesserWon': guesserWon,
    },
  };

  @override
  WhoAmIMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'confirmSecretSeen' => const ConfirmSecretSeen(),
        'countQuestion' => const CountQuestion(),
        'uncountQuestion' => const UncountQuestion(),
        'finishRound' => FinishRound(guesserWon: json['guesserWon']! as bool),
        final unknown => throw ArgumentError(
          'Unknown Who Am I? move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(WhoAmIView view) => {
    'phase': view.phase.name,
    'youAreTheGuesser': view.youAreTheGuesser,
    'secret': view.secret,
    'guesserId': view.guesserId,
    'questionsAsked': view.questionsAsked,
    'secretSeen': view.secretSeen,
    'totalPlayers': view.totalPlayers,
    'revealedSecret': view.revealedSecret,
    'guesserWon': view.guesserWon,
  };

  @override
  WhoAmIView viewFromJson(Map<String, Object?> json) => WhoAmIView(
    phase: WhoAmIPhase.values.byName(json['phase']! as String),
    youAreTheGuesser: json['youAreTheGuesser']! as bool,
    secret: json['secret'] as String?,
    guesserId: json['guesserId']! as PlayerId,
    questionsAsked: json['questionsAsked']! as int,
    secretSeen: json['secretSeen']! as bool,
    totalPlayers: json['totalPlayers']! as int,
    revealedSecret: json['revealedSecret'] as String?,
    guesserWon: json['guesserWon'] as bool?,
  );
}
