// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/round_prompts.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'bomb_pass_state.dart';

class BombPassEngine
    implements GameEngine<BombPassState, BombPassMove, BombPassView> {
  const BombPassEngine();

  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => null;

  /// Everyone who wasn't holding it.
  static const kSurvivorPoints = 1;

  @override
  BombPassState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Bomb pass needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final order = setup.players.map((p) => p.id).toList();

    const span = BombPassState.kMaxFuseMillis - BombPassState.kMinFuseMillis;

    return BombPassState(
      playerOrder: order,
      category: kBombCategories[rng.nextInt(kBombCategories.length)],
      fuseMillis: BombPassState.kMinFuseMillis + rng.nextInt(span),
      // The first seat holds the clock. In pass-and-play that's just "this
      // phone"; in Step 9 it becomes the host.
      timekeeperId: order.first,
      phase: BombPassPhase.ticking,
    );
  }

  @override
  MoveOutcome<BombPassState> applyMove(BombPassState state, BombPassMove move) {
    switch (move) {
      case Detonate(:final byTimekeeper):
        if (state.phase != BombPassPhase.ticking) {
          return const MoveRejected('The bomb has already gone off');
        }
        if (byTimekeeper != state.timekeeperId) {
          // Only the seat that was given the fuse may say it ran out.
          // Without this, any client in Step 9 could detonate on demand.
          return const MoveRejected('Only the timekeeper can detonate');
        }
        return MoveAccepted(state.copyWith(phase: BombPassPhase.blaming));

      case BlameHolder(:final holderId):
        if (state.phase != BombPassPhase.blaming) {
          return const MoveRejected('Nothing has gone off yet');
        }
        if (!state.playerOrder.contains(holderId)) {
          return const MoveRejected('Unknown player');
        }
        return MoveAccepted(
          state.copyWith(phase: BombPassPhase.result, loserId: holderId),
        );
    }
  }

  @override
  BombPassView viewFor(BombPassState state, PlayerId viewer) {
    final isResult = state.phase == BombPassPhase.result;
    final isTimekeeper = viewer == state.timekeeperId;

    return BombPassView(
      phase: state.phase,
      category: state.category,
      youAreTimekeeper: isTimekeeper,

      // The whole point. One seat gets the number; everyone else gets null.
      fuseMillis: isTimekeeper ? state.fuseMillis : null,

      totalPlayers: state.playerOrder.length,
      loserId: isResult ? state.loserId : null,
      // Afterwards it's just trivia — "that was a 47-second fuse".
      revealedFuseMillis: isResult ? state.fuseMillis : null,
    );
  }

  @override
  bool isComplete(BombPassState state) => state.phase == BombPassPhase.result;

  @override
  Map<PlayerId, int> roundScores(BombPassState state) {
    if (!isComplete(state)) return const {};
    return {for (final id in state.survivors) id: kSurvivorPoints};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(BombPassState state, BombPassMove move) =>
      switch (move) {
        // The timekeeper names themselves, so we can check it.
        Detonate(:final byTimekeeper) => AuthoredBy(byTimekeeper),
        // `holderId` is who got caught, not who is reporting it. The
        // timekeeper's device drives this.
        BlameHolder() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(BombPassMove move) => switch (move) {
    Detonate(:final byTimekeeper) => {
      'type': 'detonate',
      'byTimekeeper': byTimekeeper,
    },
    BlameHolder(:final holderId) => {'type': 'blame', 'holderId': holderId},
  };

  @override
  BombPassMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'detonate' => Detonate(json['byTimekeeper']! as PlayerId),
        'blame' => BlameHolder(json['holderId']! as PlayerId),
        final unknown => throw ArgumentError(
          'Unknown Bomb pass move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(BombPassView view) => {
    'phase': view.phase.name,
    'category': view.category,
    'fuseMillis': view.fuseMillis,
    'youAreTimekeeper': view.youAreTimekeeper,
    'totalPlayers': view.totalPlayers,
    'loserId': view.loserId,
    'revealedFuseMillis': view.revealedFuseMillis,
  };

  @override
  BombPassView viewFromJson(Map<String, Object?> json) => BombPassView(
    phase: BombPassPhase.values.byName(json['phase']! as String),
    category: json['category']! as String,
    fuseMillis: json['fuseMillis'] as int?,
    youAreTimekeeper: json['youAreTimekeeper']! as bool,
    totalPlayers: json['totalPlayers']! as int,
    loserId: json['loserId'] as PlayerId?,
    revealedFuseMillis: json['revealedFuseMillis'] as int?,
  );
}
