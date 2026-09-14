// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/round_prompts.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'categories_state.dart';

class CategoriesEngine
    implements GameEngine<CategoriesState, CategoriesMove, CategoriesView> {
  const CategoriesEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => null;

  /// One point per accepted answer, plus a bonus for topping the round.
  static const kPerAnswer = 1;
  static const kRoundWinBonus = 2;

  @override
  CategoriesState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Categories needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final pool = [...kScattergoriesCategories]..shuffle(rng);

    return CategoriesState(
      playerOrder: setup.players.map((p) => p.id).toList(),
      letter: kScattergoriesLetters[rng.nextInt(kScattergoriesLetters.length)],
      categories: pool.take(CategoriesState.kCategoryCount).toList(),
      accepted: const {},
      phase: CategoriesPhase.writing,
    );
  }

  @override
  MoveOutcome<CategoriesState> applyMove(
    CategoriesState state,
    CategoriesMove move,
  ) {
    switch (move) {
      case StartScoring():
        if (state.phase != CategoriesPhase.writing) {
          return const MoveRejected('The round is not being played');
        }
        return MoveAccepted(state.copyWith(phase: CategoriesPhase.scoring));

      case RecordScore(:final playerId, :final accepted):
        if (state.phase != CategoriesPhase.scoring) {
          return const MoveRejected('Not scoring right now');
        }
        if (!state.playerOrder.contains(playerId)) {
          return const MoveRejected('Unknown player');
        }
        if (accepted < 0 || accepted > CategoriesState.kCategoryCount) {
          // Nobody can score six out of five, and a negative is a UI bug.
          return const MoveRejected('That is not a possible number of answers');
        }

        return MoveAccepted(
          state.copyWith(accepted: {...state.accepted, playerId: accepted}),
        );

      case FinishRound():
        if (state.phase != CategoriesPhase.scoring) {
          return const MoveRejected('Nothing to finish yet');
        }
        return MoveAccepted(state.copyWith(phase: CategoriesPhase.result));
    }
  }

  @override
  CategoriesView viewFor(CategoriesState state, PlayerId viewer) {
    final isResult = state.phase == CategoriesPhase.result;

    // Everything is public in this game. The view is uniform, which is the
    // correct output of the filter rather than an absence of one.
    return CategoriesView(
      phase: state.phase,
      letter: state.letter,
      categories: state.categories,
      accepted: state.accepted,
      everyoneScored: state.everyoneScored,
      categoryCount: CategoriesState.kCategoryCount,
      totalPlayers: state.playerOrder.length,
      winners: isResult ? state.winners : null,
    );
  }

  @override
  bool isComplete(CategoriesState state) =>
      state.phase == CategoriesPhase.result;

  @override
  Map<PlayerId, int> roundScores(CategoriesState state) {
    if (!isComplete(state)) return const {};

    final scores = <PlayerId, int>{};
    for (final id in state.playerOrder) {
      final points = state.acceptedBy(id) * kPerAnswer;
      if (points > 0) scores[id] = points;
    }

    // The bonus only means something if somebody actually answered.
    if (state.topScore > 0) {
      for (final id in state.winners) {
        scores[id] = (scores[id] ?? 0) + kRoundWinBonus;
      }
    }

    return scores;
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(CategoriesState state, CategoriesMove move) =>
      switch (move) {
        // Scoring happens out loud, one list at a time, on the device holding
        // the round. `playerId` is whose list is being scored, not who typed
        // the number, so it is not an author.
        StartScoring() => const HostOnly(),
        RecordScore() => const HostOnly(),
        FinishRound() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(CategoriesMove move) => switch (move) {
    StartScoring() => {'type': 'startScoring'},
    RecordScore(:final playerId, :final accepted) => {
      'type': 'recordScore',
      'playerId': playerId,
      'accepted': accepted,
    },
    FinishRound() => {'type': 'finishRound'},
  };

  @override
  CategoriesMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'startScoring' => const StartScoring(),
        'recordScore' => RecordScore(
          playerId: json['playerId']! as PlayerId,
          accepted: json['accepted']! as int,
        ),
        'finishRound' => const FinishRound(),
        final unknown => throw ArgumentError(
          'Unknown Categories move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(CategoriesView view) => {
    'phase': view.phase.name,
    'letter': view.letter,
    'categories': view.categories,
    'accepted': view.accepted,
    'everyoneScored': view.everyoneScored,
    'categoryCount': view.categoryCount,
    'totalPlayers': view.totalPlayers,
    'winners': view.winners,
  };

  @override
  CategoriesView viewFromJson(Map<String, Object?> json) => CategoriesView(
    phase: CategoriesPhase.values.byName(json['phase']! as String),
    letter: json['letter']! as String,
    categories: (json['categories']! as List).cast<String>(),
    accepted: (json['accepted']! as Map).cast<PlayerId, int>(),
    everyoneScored: json['everyoneScored']! as bool,
    categoryCount: json['categoryCount']! as int,
    totalPlayers: json['totalPlayers']! as int,
    winners: (json['winners'] as List?)?.cast<PlayerId>(),
  );
}
