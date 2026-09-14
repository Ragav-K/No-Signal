// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/prompts.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'never_have_i_ever_state.dart';

class NeverHaveIEverEngine
    implements
        GameEngine<
          NeverHaveIEverState,
          NeverHaveIEverMove,
          NeverHaveIEverView
        > {
  const NeverHaveIEverEngine();

  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => null;

  /// Awarded to whoever has confessed to the least.
  static const kCleanestWin = 2;

  @override
  NeverHaveIEverState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Never Have I Ever needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final deck = [...kNeverHaveIEver]..shuffle(rng);

    return NeverHaveIEverState(
      playerOrder: setup.players.map((p) => p.id).toList(),
      deck: deck.sublist(1),
      currentStatement: deck.first,
      confessions: const {},
      phase: NeverHaveIEverPhase.statement,
    );
  }

  @override
  MoveOutcome<NeverHaveIEverState> applyMove(
    NeverHaveIEverState state,
    NeverHaveIEverMove move,
  ) {
    switch (move) {
      case RecordConfessions(:final confessors):
        if (state.phase != NeverHaveIEverPhase.statement) {
          return const MoveRejected('There is no statement on the table');
        }
        for (final id in confessors) {
          if (!state.playerOrder.contains(id)) {
            return const MoveRejected('Unknown player in the confession list');
          }
        }

        final updated = {...state.confessions};
        for (final id in confessors) {
          updated[id] = (updated[id] ?? 0) + 1;
        }

        final next = state.copyWith(confessions: updated);

        // Somebody just ran out of fingers — that ends it.
        if (next.eliminated.isNotEmpty) {
          return MoveAccepted(next.copyWith(phase: NeverHaveIEverPhase.result));
        }

        return MoveAccepted(_drawNext(next));

      case SkipStatement():
        if (state.phase != NeverHaveIEverPhase.statement) {
          return const MoveRejected('There is no statement to skip');
        }
        return MoveAccepted(_drawNext(state));

      case EndGame():
        if (state.phase == NeverHaveIEverPhase.result) {
          return const MoveRejected('The game is already over');
        }
        return MoveAccepted(state.copyWith(phase: NeverHaveIEverPhase.result));
    }
  }

  /// Move to the next statement, reshuffling if the deck runs dry.
  ///
  /// A group that keeps skipping can exhaust thirty statements. Ending the game
  /// because the deck ran out would feel like a bug, so it wraps.
  NeverHaveIEverState _drawNext(NeverHaveIEverState state) {
    if (state.deck.isEmpty) {
      final reshuffled = [...kNeverHaveIEver]
        ..shuffle(Random(state.confessions.length));
      return state.copyWith(
        currentStatement: reshuffled.first,
        deck: reshuffled.sublist(1),
      );
    }
    return state.copyWith(
      currentStatement: state.deck.first,
      deck: state.deck.sublist(1),
    );
  }

  @override
  NeverHaveIEverView viewFor(NeverHaveIEverState state, PlayerId viewer) {
    final isResult = state.phase == NeverHaveIEverPhase.result;

    return NeverHaveIEverView(
      phase: state.phase,
      currentStatement: state.currentStatement,
      confessions: state.confessions,
      eliminated: state.eliminated,
      fingerLimit: NeverHaveIEverState.kFingerLimit,
      statementsLeft: state.deck.length,
      totalPlayers: state.playerOrder.length,
      cleanest: isResult ? state.cleanest : null,
    );
  }

  @override
  bool isComplete(NeverHaveIEverState state) =>
      state.phase == NeverHaveIEverPhase.result;

  @override
  Map<PlayerId, int> roundScores(NeverHaveIEverState state) {
    if (!isComplete(state)) return const {};

    // Everyone tied on the fewest confessions scores. Ties are common and
    // splitting hairs over who is *marginally* more innocent isn't worth a
    // tie-break rule.
    return {for (final id in state.cleanest) id: kCleanestWin};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(
    NeverHaveIEverState state,
    NeverHaveIEverMove move,
  ) => switch (move) {
    // Confessions are counted around the table by whoever is holding the
    // phone, and `confessors` is a set of other people. Nobody signs anything.
    RecordConfessions() => const HostOnly(),
    SkipStatement() => const HostOnly(),
    EndGame() => const HostOnly(),
  };

  @override
  Map<String, Object?> moveToJson(NeverHaveIEverMove move) => switch (move) {
    RecordConfessions(:final confessors) => {
      'type': 'confess',
      'confessors': confessors.toList(),
    },
    SkipStatement() => {'type': 'skip'},
    EndGame() => {'type': 'endGame'},
  };

  @override
  NeverHaveIEverMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'confess' => RecordConfessions(
          (json['confessors']! as List).cast<PlayerId>().toSet(),
        ),
        'skip' => const SkipStatement(),
        'endGame' => const EndGame(),
        final unknown => throw ArgumentError(
          'Unknown Never Have I Ever move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(NeverHaveIEverView view) => {
    'phase': view.phase.name,
    'currentStatement': view.currentStatement,
    'confessions': view.confessions,
    'eliminated': view.eliminated,
    'fingerLimit': view.fingerLimit,
    'statementsLeft': view.statementsLeft,
    'totalPlayers': view.totalPlayers,
    'cleanest': view.cleanest,
  };

  @override
  NeverHaveIEverView viewFromJson(Map<String, Object?> json) =>
      NeverHaveIEverView(
        phase: NeverHaveIEverPhase.values.byName(json['phase']! as String),
        currentStatement: json['currentStatement']! as String,
        confessions: (json['confessions']! as Map).cast<PlayerId, int>(),
        eliminated: (json['eliminated']! as List).cast<PlayerId>(),
        fingerLimit: json['fingerLimit']! as int,
        statementsLeft: json['statementsLeft']! as int,
        totalPlayers: json['totalPlayers']! as int,
        cleanest: (json['cleanest'] as List?)?.cast<PlayerId>(),
      );
}
