// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../content/spy_locations.dart';
import 'spyfall_state.dart';

/// The rules of Spyfall.
class SpyfallEngine
    implements GameEngine<SpyfallState, SpyfallMove, SpyfallView> {
  const SpyfallEngine();

  @override
  int get minPlayers => 4;

  @override
  int? get maxPlayers => null;

  /// Each non-spy, when the spy is caught and fails their guess.
  static const kTableWin = 1;

  /// The spy, for surviving the vote or for guessing the location after being
  /// caught. One player against the room, so it's worth more.
  static const kSpyWin = 3;

  @override
  SpyfallState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Spyfall needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final location = kSpyLocations[rng.nextInt(kSpyLocations.length)];
    final order = setup.players.map((p) => p.id).toList();
    final spyId = order[rng.nextInt(order.length)];

    // Deal roles to everyone except the spy, without repeats where possible.
    final pool = [...location.roles]..shuffle(rng);
    final roles = <PlayerId, String>{};
    var i = 0;
    for (final id in order) {
      if (id == spyId) continue;
      // If a big group outruns the role list, wrap around rather than fail.
      // Two people sharing a role is survivable; a crash mid-party is not.
      roles[id] = pool[i % pool.length];
      i++;
    }

    return SpyfallState(
      playerOrder: order,
      spyId: spyId,
      location: location.name,
      roles: roles,
      locationBoard: buildSpyBoard(rng, location),
      firstQuestionerIndex: rng.nextInt(order.length),
      phase: SpyfallPhase.reveal,
      revealed: const {},
      votes: const {},
    );
  }

  @override
  MoveOutcome<SpyfallState> applyMove(SpyfallState state, SpyfallMove move) {
    switch (move) {
      case MarkRevealed(:final playerId):
        if (state.phase != SpyfallPhase.reveal) {
          return const MoveRejected('Not in the reveal phase');
        }
        if (!state.playerOrder.contains(playerId)) {
          return const MoveRejected('Unknown player');
        }
        if (state.revealed.contains(playerId)) {
          return const MoveRejected('Player has already seen their card');
        }

        final revealed = {...state.revealed, playerId};
        return MoveAccepted(
          state.copyWith(
            revealed: revealed,
            phase: revealed.length == state.playerOrder.length
                ? SpyfallPhase.question
                : SpyfallPhase.reveal,
          ),
        );

      case StartVoting():
        if (state.phase != SpyfallPhase.question) {
          return const MoveRejected('Questioning is not in progress');
        }
        return MoveAccepted(state.copyWith(phase: SpyfallPhase.vote));

      case CastVote(:final voterId, :final accusedId):
        if (state.phase != SpyfallPhase.vote) {
          return const MoveRejected('Not in the voting phase');
        }
        if (!state.playerOrder.contains(voterId)) {
          return const MoveRejected('Unknown voter');
        }
        if (!state.playerOrder.contains(accusedId)) {
          return const MoveRejected('Unknown accused player');
        }
        if (voterId == accusedId) {
          return const MoveRejected('You cannot vote for yourself');
        }
        if (state.votes.containsKey(voterId)) {
          return const MoveRejected('You have already voted');
        }

        final votes = {...state.votes, voterId: accusedId};
        final complete = votes.length == state.playerOrder.length;
        final voted = state.copyWith(votes: votes);

        if (!complete) return MoveAccepted(voted);

        // Catching the spy isn't the end — they get one shot at the location.
        // Otherwise a spy who was rumbled in the first minute has nothing left
        // to play for, and the last five minutes are dead time for them.
        return MoveAccepted(
          voted.copyWith(
            phase: voted.spyWasVotedOut
                ? SpyfallPhase.spyGuess
                : SpyfallPhase.result,
          ),
        );

      case SubmitSpyGuess(:final location):
        if (state.phase != SpyfallPhase.spyGuess) {
          return const MoveRejected('The spy is not guessing right now');
        }
        if (!state.locationBoard.contains(location)) {
          return const MoveRejected('That location is not on the board');
        }
        return MoveAccepted(
          state.copyWith(spyGuess: location, phase: SpyfallPhase.result),
        );
    }
  }

  @override
  SpyfallView viewFor(SpyfallState state, PlayerId viewer) {
    final isResult = state.phase == SpyfallPhase.result;
    final isSpy = state.isSpy(viewer);

    return SpyfallView(
      phase: state.phase,

      // Unlike Imposter, the spy *is* told. They have to bluff knowingly from
      // nothing, which is a different and more stressful job than not knowing
      // whether you're the odd one out.
      youAreTheSpy: isSpy,
      yourLocation: state.locationFor(viewer),
      yourRole: state.roleFor(viewer),

      locationBoard: state.locationBoard,
      questionOrder: state.questionOrder,
      youAskFirst: state.questionOrder.first == viewer,
      youHaveRevealed: state.revealed.contains(viewer),
      youHaveVoted: state.votes.containsKey(viewer),
      revealedCount: state.revealed.length,
      votesCast: state.votes.length,
      totalPlayers: state.playerOrder.length,

      spyId: isResult ? state.spyId : null,
      votedOut: isResult ? state.votedOut : null,
      actualLocation: isResult ? state.location : null,
      spyGuess: isResult ? state.spyGuess : null,
      spyWasVotedOut: isResult ? state.spyWasVotedOut : null,
      spyWins: isResult ? state.spyWins : null,
      voteTally: isResult ? state.voteTally : null,
    );
  }

  @override
  bool isComplete(SpyfallState state) => state.phase == SpyfallPhase.result;

  @override
  Map<PlayerId, int> roundScores(SpyfallState state) {
    if (!isComplete(state)) return const {};

    if (state.spyWins) return {state.spyId: kSpyWin};

    return {
      for (final id in state.playerOrder)
        if (id != state.spyId) id: kTableWin,
    };
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(SpyfallState state, SpyfallMove move) =>
      switch (move) {
        MarkRevealed(:final playerId) => AuthoredBy(playerId),
        CastVote(:final voterId) => AuthoredBy(voterId),
        StartVoting() => const HostOnly(),
        // The move itself carries only a location, but the state knows exactly
        // one person is allowed to guess.
        SubmitSpyGuess() => AuthoredBy(state.spyId),
      };

  @override
  Map<String, Object?> moveToJson(SpyfallMove move) => switch (move) {
    MarkRevealed(:final playerId) => {
      'type': 'markRevealed',
      'playerId': playerId,
    },
    StartVoting() => {'type': 'startVoting'},
    CastVote(:final voterId, :final accusedId) => {
      'type': 'castVote',
      'voterId': voterId,
      'accusedId': accusedId,
    },
    SubmitSpyGuess(:final location) => {
      'type': 'spyGuess',
      'location': location,
    },
  };

  @override
  SpyfallMove moveFromJson(Map<String, Object?> json) => switch (json['type']
      as String?) {
    'markRevealed' => MarkRevealed(json['playerId']! as PlayerId),
    'startVoting' => const StartVoting(),
    'castVote' => CastVote(
      voterId: json['voterId']! as PlayerId,
      accusedId: json['accusedId']! as PlayerId,
    ),
    'spyGuess' => SubmitSpyGuess(json['location']! as String),
    final unknown => throw ArgumentError('Unknown Spyfall move type: $unknown'),
  };

  @override
  Map<String, Object?> viewToJson(SpyfallView view) => {
    'phase': view.phase.name,
    'youAreTheSpy': view.youAreTheSpy,
    'yourLocation': view.yourLocation,
    'yourRole': view.yourRole,
    'locationBoard': view.locationBoard,
    'questionOrder': view.questionOrder,
    'youAskFirst': view.youAskFirst,
    'youHaveRevealed': view.youHaveRevealed,
    'youHaveVoted': view.youHaveVoted,
    'revealedCount': view.revealedCount,
    'votesCast': view.votesCast,
    'totalPlayers': view.totalPlayers,
    'spyId': view.spyId,
    'votedOut': view.votedOut,
    'actualLocation': view.actualLocation,
    'spyGuess': view.spyGuess,
    'spyWasVotedOut': view.spyWasVotedOut,
    'spyWins': view.spyWins,
    'voteTally': view.voteTally,
  };

  @override
  SpyfallView viewFromJson(Map<String, Object?> json) => SpyfallView(
    phase: SpyfallPhase.values.byName(json['phase']! as String),
    youAreTheSpy: json['youAreTheSpy']! as bool,
    yourLocation: json['yourLocation'] as String?,
    yourRole: json['yourRole'] as String?,
    locationBoard: (json['locationBoard']! as List).cast<String>(),
    questionOrder: (json['questionOrder']! as List).cast<PlayerId>(),
    youAskFirst: json['youAskFirst']! as bool,
    youHaveRevealed: json['youHaveRevealed']! as bool,
    youHaveVoted: json['youHaveVoted']! as bool,
    revealedCount: json['revealedCount']! as int,
    votesCast: json['votesCast']! as int,
    totalPlayers: json['totalPlayers']! as int,
    spyId: json['spyId'] as PlayerId?,
    votedOut: json['votedOut'] as PlayerId?,
    actualLocation: json['actualLocation'] as String?,
    spyGuess: json['spyGuess'] as String?,
    spyWasVotedOut: json['spyWasVotedOut'] as bool?,
    spyWins: json['spyWins'] as bool?,
    voteTally: (json['voteTally'] as Map?)?.cast<PlayerId, int>(),
  );
}
