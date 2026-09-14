// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/would_you_rather_prompts.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'would_you_rather_state.dart';

/// Would You Rather: a prompt shown face-up to the whole table, everyone
/// taps A or B at once, the split is revealed, repeat.
///
/// ## Scoring: "majority rules"
///
/// There is no real winner or loser to a would-you-rather question — both
/// answers are equally "correct" by design, so scoring on *which side you
/// picked* would be arbitrary. Instead this engine awards one point per
/// round to everyone who ends up in the majority: it rewards reading the
/// room / being unsurprising rather than being "right", which is a fair
/// thing to give a small point for and gives the RoundScores screen at the
/// end something to show. A tie (even split, including 0-0 if everyone
/// abstains) awards nobody that round — there is no majority to be in.
///
/// This is a deliberate choice over "0 scores for laughs": the app's other
/// content-deck games (Never Have I Ever, Truth or Dare) all feed
/// [roundScores] into the shared scoreboard, and a game that always returns
/// empty would be the odd one out for no real benefit — the majority-rules
/// rule costs nothing socially (nobody is eliminated or humiliated by it)
/// while giving the running scoreboard something meaningful to add up.
class WouldYouRatherEngine
    implements
        GameEngine<WouldYouRatherState, WouldYouRatherMove, WouldYouRatherView> {
  const WouldYouRatherEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 10;

  /// Points awarded to each player in the majority, per round.
  static const kMajorityPoint = 1;

  /// The game ends after this many rounds, or when the deck runs dry —
  /// whichever comes first.
  static const kRoundLimit = 10;

  @override
  WouldYouRatherState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Would You Rather needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }
    if (maxPlayers != null && setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Would You Rather supports at most $maxPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final deck = [...kWouldYouRather]..shuffle(rng);

    return WouldYouRatherState(
      playerOrder: setup.players.map((p) => p.id).toList(),
      deck: deck.sublist(1),
      currentPrompt: deck.first,
      votes: const {},
      round: 1,
      roundLimit: kRoundLimit,
      scores: const {},
      phase: WouldYouRatherPhase.voting,
    );
  }

  @override
  MoveOutcome<WouldYouRatherState> applyMove(
    WouldYouRatherState state,
    WouldYouRatherMove move,
  ) {
    switch (move) {
      case RecordVotes(:final choices):
        if (state.phase != WouldYouRatherPhase.voting) {
          return const MoveRejected('There is no prompt open for voting');
        }
        for (final id in choices.keys) {
          if (!state.playerOrder.contains(id)) {
            return const MoveRejected('Unknown player in the vote map');
          }
        }

        // Non-voters abstain rather than the move being rejected outright —
        // requiring every single player to tap before the group can move on
        // would let one distracted person stall the table. Abstentions just
        // don't count toward either side or the majority.
        final next = state.copyWith(
          votes: {...choices},
          phase: WouldYouRatherPhase.result,
        );
        return MoveAccepted(_applyMajorityScore(next));

      case NextPrompt():
        if (state.phase != WouldYouRatherPhase.result) {
          return const MoveRejected('There is no revealed split to move on from');
        }
        if (state.round >= state.roundLimit || state.deck.isEmpty) {
          return MoveAccepted(state.copyWith(phase: WouldYouRatherPhase.gameOver));
        }
        return MoveAccepted(_drawNext(state));

      case SkipPrompt():
        if (state.phase != WouldYouRatherPhase.voting) {
          return const MoveRejected('There is no prompt to skip');
        }
        if (state.round >= state.roundLimit || state.deck.isEmpty) {
          return MoveAccepted(state.copyWith(phase: WouldYouRatherPhase.gameOver));
        }
        return MoveAccepted(_drawNext(state.copyWith(votes: const {})));

      case EndGame():
        if (state.phase == WouldYouRatherPhase.gameOver) {
          return const MoveRejected('The game is already over');
        }
        return MoveAccepted(state.copyWith(phase: WouldYouRatherPhase.gameOver));
    }
  }

  /// Adds this round's majority point to the running scores. A tie (including
  /// a round nobody voted in) awards nobody.
  WouldYouRatherState _applyMajorityScore(WouldYouRatherState state) {
    final a = state.votedA;
    final b = state.votedB;
    if (a.length == b.length) return state;

    final majority = a.length > b.length ? a : b;
    final updated = {...state.scores};
    for (final id in majority) {
      updated[id] = (updated[id] ?? 0) + kMajorityPoint;
    }
    return state.copyWith(scores: updated);
  }

  /// Move to the next prompt and the next round, clearing this round's votes.
  WouldYouRatherState _drawNext(WouldYouRatherState state) {
    return state.copyWith(
      currentPrompt: state.deck.first,
      deck: state.deck.sublist(1),
      votes: const {},
      round: state.round + 1,
      phase: WouldYouRatherPhase.voting,
    );
  }

  @override
  WouldYouRatherView viewFor(WouldYouRatherState state, PlayerId viewer) {
    final showSplit =
        state.phase == WouldYouRatherPhase.result ||
        state.phase == WouldYouRatherPhase.gameOver;

    return WouldYouRatherView(
      phase: state.phase,
      currentPrompt: state.currentPrompt,
      votes: state.votes,
      round: state.round,
      roundLimit: state.roundLimit,
      promptsLeft: state.deck.length,
      scores: state.scores,
      totalPlayers: state.playerOrder.length,
      countA: showSplit ? state.votedA.length : null,
      countB: showSplit ? state.votedB.length : null,
      majority: showSplit
          ? (state.votedA.length == state.votedB.length
                ? const []
                : (state.votedA.length > state.votedB.length
                      ? state.votedA
                      : state.votedB))
          : null,
    );
  }

  @override
  bool isComplete(WouldYouRatherState state) =>
      state.phase == WouldYouRatherPhase.gameOver;

  @override
  Map<PlayerId, int> roundScores(WouldYouRatherState state) {
    if (!isComplete(state)) return const {};
    return state.scores;
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(
    WouldYouRatherState state,
    WouldYouRatherMove move,
  ) => switch (move) {
    // Votes are tallied around the table by whoever is holding the phone,
    // and `choices` names other people. Nobody signs anything.
    RecordVotes() => const HostOnly(),
    NextPrompt() => const HostOnly(),
    SkipPrompt() => const HostOnly(),
    EndGame() => const HostOnly(),
  };

  @override
  Map<String, Object?> moveToJson(WouldYouRatherMove move) => switch (move) {
    RecordVotes(:final choices) => {'type': 'recordVotes', 'choices': choices},
    NextPrompt() => {'type': 'nextPrompt'},
    SkipPrompt() => {'type': 'skip'},
    EndGame() => {'type': 'endGame'},
  };

  @override
  WouldYouRatherMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'recordVotes' => RecordVotes(
          (json['choices']! as Map).cast<PlayerId, bool>(),
        ),
        'nextPrompt' => const NextPrompt(),
        'skip' => const SkipPrompt(),
        'endGame' => const EndGame(),
        final unknown => throw ArgumentError(
          'Unknown Would You Rather move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(WouldYouRatherView view) => {
    'phase': view.phase.name,
    'currentPrompt': {
      'optionA': view.currentPrompt.optionA,
      'optionB': view.currentPrompt.optionB,
    },
    'votes': view.votes,
    'round': view.round,
    'roundLimit': view.roundLimit,
    'promptsLeft': view.promptsLeft,
    'scores': view.scores,
    'totalPlayers': view.totalPlayers,
    'countA': view.countA,
    'countB': view.countB,
    'majority': view.majority,
  };

  @override
  WouldYouRatherView viewFromJson(Map<String, Object?> json) =>
      WouldYouRatherView(
        phase: WouldYouRatherPhase.values.byName(json['phase']! as String),
        currentPrompt: (
          optionA: (json['currentPrompt']! as Map)['optionA']! as String,
          optionB: (json['currentPrompt']! as Map)['optionB']! as String,
        ),
        votes: (json['votes']! as Map).cast<PlayerId, bool>(),
        round: json['round']! as int,
        roundLimit: json['roundLimit']! as int,
        promptsLeft: json['promptsLeft']! as int,
        scores: (json['scores']! as Map).cast<PlayerId, int>(),
        totalPlayers: json['totalPlayers']! as int,
        countA: json['countA'] as int?,
        countB: json['countB'] as int?,
        majority: (json['majority'] as List?)?.cast<PlayerId>(),
      );
}
