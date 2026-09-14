// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/secret_words.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'pictionary_state.dart';

class PictionaryEngine
    implements GameEngine<PictionaryState, PictionaryMove, PictionaryView> {
  const PictionaryEngine();

  /// One drawer plus at least two guessing — with a single guesser there is no
  /// race, and the drawer may as well just tell them.
  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => null;

  static const kGuesserWin = 2;

  /// The drawer scores too when someone gets it. A drawer who gains nothing
  /// from being understood has no reason to draw well.
  static const kDrawerWin = 1;

  @override
  PictionaryState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Pictionary needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final order = setup.players.map((p) => p.id).toList();

    final pool = secretWordsFor(
      categoryId: setup.categoryId,
      difficulty: _difficultyFrom(setup.difficulty),
    );

    return PictionaryState(
      playerOrder: order,
      drawerId: order[rng.nextInt(order.length)],
      word: pool[rng.nextInt(pool.length)].text,
      phase: PictionaryPhase.reveal,
    );
  }

  static Difficulty? _difficultyFrom(String? raw) => switch (raw) {
    'easy' => Difficulty.easy,
    'medium' => Difficulty.medium,
    'hard' => Difficulty.hard,
    _ => null,
  };

  @override
  MoveOutcome<PictionaryState> applyMove(
    PictionaryState state,
    PictionaryMove move,
  ) {
    switch (move) {
      case StartDrawing():
        if (state.phase != PictionaryPhase.reveal) {
          return const MoveRejected('The round has already started');
        }
        return MoveAccepted(state.copyWith(phase: PictionaryPhase.drawing));

      case DeclareGuesser(:final guesserId):
        if (state.phase != PictionaryPhase.drawing) {
          return const MoveRejected('Nobody is drawing right now');
        }
        if (!state.playerOrder.contains(guesserId)) {
          return const MoveRejected('Unknown player');
        }
        if (guesserId == state.drawerId) {
          return const MoveRejected('The drawer cannot guess their own word');
        }
        return MoveAccepted(
          state.copyWith(phase: PictionaryPhase.result, winnerId: guesserId),
        );

      case GiveUp():
        if (state.phase != PictionaryPhase.drawing) {
          return const MoveRejected('Nobody is drawing right now');
        }
        return MoveAccepted(state.copyWith(phase: PictionaryPhase.result));
    }
  }

  @override
  PictionaryView viewFor(PictionaryState state, PlayerId viewer) {
    final isResult = state.phase == PictionaryPhase.result;

    return PictionaryView(
      phase: state.phase,
      word: state.wordFor(viewer),
      drawerId: state.drawerId,
      youAreDrawing: state.isDrawer(viewer),
      totalPlayers: state.playerOrder.length,
      revealedWord: isResult ? state.word : null,
      winnerId: isResult ? state.winnerId : null,
      nobodyGuessed: isResult ? state.winnerId == null : null,
    );
  }

  @override
  bool isComplete(PictionaryState state) =>
      state.phase == PictionaryPhase.result;

  @override
  Map<PlayerId, int> roundScores(PictionaryState state) {
    if (!isComplete(state)) return const {};

    final winner = state.winnerId;
    if (winner == null) return const {};

    return {winner: kGuesserWin, state.drawerId: kDrawerWin};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(PictionaryState state, PictionaryMove move) =>
      switch (move) {
        // `guesserId` is who shouted the right answer, reported by the drawer.
        // It names a third party, not the sender.
        StartDrawing() => const HostOnly(),
        DeclareGuesser() => const HostOnly(),
        GiveUp() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(PictionaryMove move) => switch (move) {
    StartDrawing() => {'type': 'startDrawing'},
    DeclareGuesser(:final guesserId) => {
      'type': 'declareGuesser',
      'guesserId': guesserId,
    },
    GiveUp() => {'type': 'giveUp'},
  };

  @override
  PictionaryMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'startDrawing' => const StartDrawing(),
        'declareGuesser' => DeclareGuesser(json['guesserId']! as PlayerId),
        'giveUp' => const GiveUp(),
        final unknown => throw ArgumentError(
          'Unknown Pictionary move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(PictionaryView view) => {
    'phase': view.phase.name,
    'word': view.word,
    'drawerId': view.drawerId,
    'youAreDrawing': view.youAreDrawing,
    'totalPlayers': view.totalPlayers,
    'revealedWord': view.revealedWord,
    'winnerId': view.winnerId,
    'nobodyGuessed': view.nobodyGuessed,
  };

  @override
  PictionaryView viewFromJson(Map<String, Object?> json) => PictionaryView(
    phase: PictionaryPhase.values.byName(json['phase']! as String),
    word: json['word'] as String?,
    drawerId: json['drawerId']! as PlayerId,
    youAreDrawing: json['youAreDrawing']! as bool,
    totalPlayers: json['totalPlayers']! as int,
    revealedWord: json['revealedWord'] as String?,
    winnerId: json['winnerId'] as PlayerId?,
    nobodyGuessed: json['nobodyGuessed'] as bool?,
  );
}
