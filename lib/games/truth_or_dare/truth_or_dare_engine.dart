// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/prompts.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'truth_or_dare_state.dart';

class TruthOrDareEngine
    implements GameEngine<TruthOrDareState, TruthOrDareMove, TruthOrDareView> {
  const TruthOrDareEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => null;

  /// A dare is worth more than a truth. Standing up and doing something silly
  /// in front of everyone costs more than answering a question, and the scoring
  /// should nudge people towards the option that makes the evening better.
  static const kDareWin = 2;
  static const kTruthWin = 1;

  @override
  TruthOrDareState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Truth or Dare needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);

    return TruthOrDareState(
      playerOrder: setup.players.map((p) => p.id).toList(),
      // Start on a random player rather than the first in the roster, so the
      // same person isn't always opening the evening.
      turnIndex: rng.nextInt(setup.playerCount),
      truthDeck: [...kTruths]..shuffle(rng),
      dareDeck: [...kDares]..shuffle(rng),
      truthsDone: const {},
      daresDone: const {},
      passed: const {},
      phase: TruthOrDarePhase.choosing,
    );
  }

  @override
  MoveOutcome<TruthOrDareState> applyMove(
    TruthOrDareState state,
    TruthOrDareMove move,
  ) {
    switch (move) {
      case ChoosePrompt(:final kind):
        if (state.phase != TruthOrDarePhase.choosing) {
          return const MoveRejected('Not choosing a prompt right now');
        }

        final deck = kind == PromptKind.truth
            ? state.truthDeck
            : state.dareDeck;

        // Decks are long, but a marathon session can still empty one. Reshuffle
        // rather than refuse — running out of dares must not end the game.
        final refilled = deck.isEmpty
            ? ([...(kind == PromptKind.truth ? kTruths : kDares)]
                ..shuffle(Random(state.totalChallenges)))
            : deck;

        final drawn = refilled.first;
        final rest = refilled.sublist(1);

        return MoveAccepted(
          state.copyWith(
            phase: TruthOrDarePhase.prompt,
            currentKind: kind,
            currentPrompt: drawn,
            truthDeck: kind == PromptKind.truth ? rest : state.truthDeck,
            dareDeck: kind == PromptKind.dare ? rest : state.dareDeck,
          ),
        );

      case ResolvePrompt(:final completed):
        if (state.phase != TruthOrDarePhase.prompt) {
          return const MoveRejected('There is no prompt to resolve');
        }

        final player = state.currentPlayer;
        final wasDare = state.currentKind == PromptKind.dare;

        Map<PlayerId, int> bump(Map<PlayerId, int> m) => {
          ...m,
          player: (m[player] ?? 0) + 1,
        };

        return MoveAccepted(
          state.copyWith(
            phase: TruthOrDarePhase.choosing,
            turnIndex: state.turnIndex + 1,
            truthsDone: completed && !wasDare
                ? bump(state.truthsDone)
                : state.truthsDone,
            daresDone: completed && wasDare
                ? bump(state.daresDone)
                : state.daresDone,
            passed: completed ? state.passed : bump(state.passed),
            clearPrompt: true,
          ),
        );

      case EndGame():
        if (state.phase == TruthOrDarePhase.result) {
          return const MoveRejected('The game is already over');
        }
        return MoveAccepted(state.copyWith(phase: TruthOrDarePhase.result));
    }
  }

  @override
  TruthOrDareView viewFor(TruthOrDareState state, PlayerId viewer) {
    // Identical for everyone: this game hides nothing. Rule #3 still applies,
    // it simply has nothing to filter.
    return TruthOrDareView(
      phase: state.phase,
      currentPlayer: state.currentPlayer,
      currentKind: state.currentKind,
      currentPrompt: state.currentPrompt,
      truthsDone: state.truthsDone,
      daresDone: state.daresDone,
      passed: state.passed,
      truthsLeft: state.truthDeck.length,
      daresLeft: state.dareDeck.length,
      totalPlayers: state.playerOrder.length,
    );
  }

  @override
  bool isComplete(TruthOrDareState state) =>
      state.phase == TruthOrDarePhase.result;

  @override
  Map<PlayerId, int> roundScores(TruthOrDareState state) {
    if (!isComplete(state)) return const {};

    final scores = <PlayerId, int>{};
    for (final id in state.playerOrder) {
      final points =
          (state.truthsDone[id] ?? 0) * kTruthWin +
          (state.daresDone[id] ?? 0) * kDareWin;
      if (points > 0) scores[id] = points;
    }
    return scores;
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(TruthOrDareState state, TruthOrDareMove move) =>
      switch (move) {
        // Choosing and answering both belong to whoever's turn it is —
        // picking somebody else's truth-or-dare for them is the whole prank.
        ChoosePrompt() => AuthoredBy(state.currentPlayer),
        ResolvePrompt() => AuthoredBy(state.currentPlayer),
        EndGame() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(TruthOrDareMove move) => switch (move) {
    ChoosePrompt(:final kind) => {'type': 'choose', 'kind': kind.name},
    ResolvePrompt(:final completed) => {
      'type': 'resolve',
      'completed': completed,
    },
    EndGame() => {'type': 'endGame'},
  };

  @override
  TruthOrDareMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'choose' => ChoosePrompt(
          PromptKind.values.byName(json['kind']! as String),
        ),
        'resolve' => ResolvePrompt(completed: json['completed']! as bool),
        'endGame' => const EndGame(),
        final unknown => throw ArgumentError(
          'Unknown Truth or Dare move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(TruthOrDareView view) => {
    'phase': view.phase.name,
    'currentPlayer': view.currentPlayer,
    'currentKind': view.currentKind?.name,
    'currentPrompt': view.currentPrompt,
    'truthsDone': view.truthsDone,
    'daresDone': view.daresDone,
    'passed': view.passed,
    'truthsLeft': view.truthsLeft,
    'daresLeft': view.daresLeft,
    'totalPlayers': view.totalPlayers,
  };

  @override
  TruthOrDareView viewFromJson(Map<String, Object?> json) => TruthOrDareView(
    phase: TruthOrDarePhase.values.byName(json['phase']! as String),
    currentPlayer: json['currentPlayer']! as PlayerId,
    currentKind: json['currentKind'] == null
        ? null
        : PromptKind.values.byName(json['currentKind']! as String),
    currentPrompt: json['currentPrompt'] as String?,
    truthsDone: (json['truthsDone']! as Map).cast<PlayerId, int>(),
    daresDone: (json['daresDone']! as Map).cast<PlayerId, int>(),
    passed: (json['passed']! as Map).cast<PlayerId, int>(),
    truthsLeft: json['truthsLeft']! as int,
    daresLeft: json['daresLeft']! as int,
    totalPlayers: json['totalPlayers']! as int,
  );
}
