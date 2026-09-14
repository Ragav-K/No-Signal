// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/most_likely_to_prompts.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'most_likely_to_state.dart';

class MostLikelyToEngine
    implements GameEngine<MostLikelyToState, MostLikelyToMove, MostLikelyToView> {
  const MostLikelyToEngine();

  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => 10;

  /// Awarded to whoever gets the most votes in a round. Ties split it —
  /// everyone tied at the top scores the full point, not a fraction of one.
  /// A group vote that lands three-way tied is a real outcome, not a rounding
  /// problem, and a fractional point would be a lie about what happened.
  static const kRoundWin = 1;

  @override
  MostLikelyToState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Most Likely To needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final deck = [...kMostLikelyToPrompts]..shuffle(rng);

    return MostLikelyToState(
      playerOrder: setup.players.map((p) => p.id).toList(),
      deck: deck.sublist(1),
      currentPrompt: deck.first,
      roundNumber: 1,
      roundLimit: MostLikelyToState.kRoundLimit,
      scores: const {},
      phase: MostLikelyToPhase.voting,
    );
  }

  @override
  MoveOutcome<MostLikelyToState> applyMove(
    MostLikelyToState state,
    MostLikelyToMove move,
  ) {
    switch (move) {
      case RecordVotes(:final votes):
        if (state.phase != MostLikelyToPhase.voting) {
          return const MoveRejected('There is no prompt on the table');
        }

        final players = state.playerOrder.toSet();
        if (votes.keys.toSet().length != players.length ||
            !votes.keys.toSet().containsAll(players)) {
          return const MoveRejected('Every player must vote');
        }
        for (final entry in votes.entries) {
          if (!players.contains(entry.key) || !players.contains(entry.value)) {
            return const MoveRejected('Unknown player in the vote list');
          }
          if (entry.key == entry.value) {
            return const MoveRejected('A player cannot vote for themselves');
          }
        }

        final counts = <PlayerId, int>{};
        for (final votedFor in votes.values) {
          counts[votedFor] = (counts[votedFor] ?? 0) + 1;
        }
        final topCount = counts.values.fold(0, max);
        final winners = counts.entries
            .where((e) => e.value == topCount)
            .map((e) => e.key)
            .toList();

        final updatedScores = {...state.scores};
        for (final id in winners) {
          updatedScores[id] = (updatedScores[id] ?? 0) + kRoundWin;
        }

        return MoveAccepted(
          state.copyWith(
            phase: MostLikelyToPhase.roundResult,
            scores: updatedScores,
            lastVotes: votes,
            lastWinners: winners,
          ),
        );

      case SkipPrompt():
        if (state.phase != MostLikelyToPhase.voting) {
          return const MoveRejected('There is no prompt to skip');
        }
        return MoveAccepted(_advance(state));

      case NextPrompt():
        if (state.phase != MostLikelyToPhase.roundResult) {
          return const MoveRejected('There is no tallied round to move on from');
        }
        return MoveAccepted(_advance(state));

      case EndGame():
        if (state.phase == MostLikelyToPhase.gameOver) {
          return const MoveRejected('The game is already over');
        }
        return MoveAccepted(state.copyWith(phase: MostLikelyToPhase.gameOver));
    }
  }

  /// Move past the current round, ending the match if it was the last round
  /// this match allows for, or if the deck is out of prompts.
  MostLikelyToState _advance(MostLikelyToState state) {
    if (state.roundNumber >= state.roundLimit || state.deck.isEmpty) {
      return state.copyWith(phase: MostLikelyToPhase.gameOver);
    }
    return state.copyWith(
      phase: MostLikelyToPhase.voting,
      roundNumber: state.roundNumber + 1,
      currentPrompt: state.deck.first,
      deck: state.deck.sublist(1),
    );
  }

  @override
  MostLikelyToView viewFor(MostLikelyToState state, PlayerId viewer) {
    final tallied = state.lastVotes != null;

    return MostLikelyToView(
      phase: state.phase,
      currentPrompt: state.phase == MostLikelyToPhase.gameOver
          ? null
          : state.currentPrompt,
      roundNumber: state.roundNumber,
      roundLimit: state.roundLimit,
      scores: state.scores,
      promptsLeft: state.deck.length,
      totalPlayers: state.playerOrder.length,
      lastVoteCounts: tallied ? state.lastVoteCounts : null,
      lastWinners: tallied ? state.lastWinners : null,
    );
  }

  @override
  bool isComplete(MostLikelyToState state) =>
      state.phase == MostLikelyToPhase.gameOver;

  @override
  Map<PlayerId, int> roundScores(MostLikelyToState state) {
    if (!isComplete(state)) return const {};
    return state.scores;
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(MostLikelyToState state, MostLikelyToMove move) =>
      switch (move) {
        // Votes are collected around the table by whoever is holding the
        // phone and submitted as one finished ballot. Nobody signs anything.
        RecordVotes() => const HostOnly(),
        SkipPrompt() => const HostOnly(),
        NextPrompt() => const HostOnly(),
        EndGame() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(MostLikelyToMove move) => switch (move) {
    RecordVotes(:final votes) => {'type': 'recordVotes', 'votes': votes},
    SkipPrompt() => {'type': 'skip'},
    NextPrompt() => {'type': 'next'},
    EndGame() => {'type': 'endGame'},
  };

  @override
  MostLikelyToMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'recordVotes' => RecordVotes(
          (json['votes']! as Map).cast<PlayerId, PlayerId>(),
        ),
        'skip' => const SkipPrompt(),
        'next' => const NextPrompt(),
        'endGame' => const EndGame(),
        final unknown => throw ArgumentError(
          'Unknown Most Likely To move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(MostLikelyToView view) => {
    'phase': view.phase.name,
    'currentPrompt': view.currentPrompt,
    'roundNumber': view.roundNumber,
    'roundLimit': view.roundLimit,
    'scores': view.scores,
    'promptsLeft': view.promptsLeft,
    'totalPlayers': view.totalPlayers,
    'lastVoteCounts': view.lastVoteCounts,
    'lastWinners': view.lastWinners,
  };

  @override
  MostLikelyToView viewFromJson(Map<String, Object?> json) => MostLikelyToView(
    phase: MostLikelyToPhase.values.byName(json['phase']! as String),
    currentPrompt: json['currentPrompt'] as String?,
    roundNumber: json['roundNumber']! as int,
    roundLimit: json['roundLimit']! as int,
    scores: (json['scores']! as Map).cast<PlayerId, int>(),
    promptsLeft: json['promptsLeft']! as int,
    totalPlayers: json['totalPlayers']! as int,
    lastVoteCounts: (json['lastVoteCounts'] as Map?)?.cast<PlayerId, int>(),
    lastWinners: (json['lastWinners'] as List?)?.cast<PlayerId>(),
  );
}
