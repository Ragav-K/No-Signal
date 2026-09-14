// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'werewolf_state.dart';

class WerewolfEngine
    implements GameEngine<WerewolfState, WerewolfMove, WerewolfView> {
  const WerewolfEngine();

  @override
  int get minPlayers => 7;

  @override
  int? get maxPlayers => null;

  /// Each member of the winning side.
  static const kWinnerPoints = 2;

  /// How many wolves for a given table size.
  ///
  /// Ratios matter more here than in any other game in the pack. Too few and
  /// the village wins by luck; too many and the wolves reach parity before the
  /// village has learned anything. These are the long-standing tabletop
  /// numbers rather than anything I invented.
  static int wolvesFor(int playerCount) {
    if (playerCount < 9) return 2;
    if (playerCount < 13) return 3;
    return 4;
  }

  @override
  WerewolfState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Werewolf needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final order = setup.players.map((p) => p.id).toList();

    final shuffled = [...order]..shuffle(rng);
    final roles = <PlayerId, WerewolfRole>{};

    var i = 0;
    for (var w = 0; w < wolvesFor(order.length); w++) {
      roles[shuffled[i++]] = WerewolfRole.werewolf;
    }
    // Exactly one of each power role. A second seer would halve the game's
    // length; a second doctor makes kills nearly impossible.
    roles[shuffled[i++]] = WerewolfRole.seer;
    roles[shuffled[i++]] = WerewolfRole.doctor;
    for (; i < shuffled.length; i++) {
      roles[shuffled[i]] = WerewolfRole.villager;
    }

    return WerewolfState(
      playerOrder: order,
      roles: roles,
      alive: order.toSet(),
      revealed: const {},
      nightNumber: 1,
      phase: WerewolfPhase.reveal,
      wolfVotes: const {},
      seerFindings: const {},
      lastNightDeaths: const [],
      dayVotes: const {},
    );
  }

  @override
  MoveOutcome<WerewolfState> applyMove(WerewolfState state, WerewolfMove move) {
    switch (move) {
      case MarkRoleSeen(:final playerId):
        if (state.phase != WerewolfPhase.reveal) {
          return const MoveRejected('Roles are not being handed out');
        }
        if (!state.playerOrder.contains(playerId)) {
          return const MoveRejected('Unknown player');
        }
        if (state.revealed.contains(playerId)) {
          return const MoveRejected('That player has already looked');
        }

        final revealed = {...state.revealed, playerId};
        return MoveAccepted(
          state.copyWith(
            revealed: revealed,
            phase: revealed.length == state.playerOrder.length
                ? WerewolfPhase.nightWolves
                : WerewolfPhase.reveal,
          ),
        );

      case WolfNominate(:final wolfId, :final targetId):
        if (state.phase != WerewolfPhase.nightWolves) {
          return const MoveRejected('The wolves are not awake');
        }
        if (state.roleOf(wolfId) != WerewolfRole.werewolf ||
            !state.isAlive(wolfId)) {
          return const MoveRejected('Only a living wolf may nominate');
        }
        if (!state.isAlive(targetId)) {
          return const MoveRejected('That player is already dead');
        }
        if (state.roleOf(targetId) == WerewolfRole.werewolf) {
          // Wolves eating each other is a legal variant, but it turns a social
          // game into a coin flip and is almost always a misclick.
          return const MoveRejected('Wolves do not eat their own');
        }
        if (state.wolfVotes.containsKey(wolfId)) {
          return const MoveRejected('That wolf has already chosen');
        }

        final votes = {...state.wolfVotes, wolfId: targetId};
        final next = state.copyWith(wolfVotes: votes);

        return MoveAccepted(next.allWolvesVoted ? _afterWolves(next) : next);

      case SeerInspect(:final targetId):
        if (state.phase != WerewolfPhase.nightSeer) {
          return const MoveRejected('The seer is not awake');
        }
        if (!state.isAlive(targetId)) {
          return const MoveRejected('That player is already dead');
        }
        if (targetId == state.seerId) {
          return const MoveRejected('The seer already knows about themselves');
        }

        final findings = {
          ...state.seerFindings,
          targetId: state.roleOf(targetId) == WerewolfRole.werewolf,
        };

        return MoveAccepted(
          _afterSeer(
            state.copyWith(seerTarget: targetId, seerFindings: findings),
          ),
        );

      case DoctorProtect(:final targetId):
        if (state.phase != WerewolfPhase.nightDoctor) {
          return const MoveRejected('The doctor is not awake');
        }
        if (!state.isAlive(targetId)) {
          return const MoveRejected('That player is already dead');
        }
        if (targetId == state.previousDoctorTarget) {
          // Otherwise the doctor parks on one person and the wolves can never
          // kill anybody.
          return const MoveRejected(
            'You protected them last night — pick someone else',
          );
        }

        return MoveAccepted(
          _resolveNight(state.copyWith(doctorTarget: targetId)),
        );

      case AcknowledgeDay():
        if (state.phase != WerewolfPhase.dayAnnounce) {
          return const MoveRejected('There is no announcement to hear');
        }
        final outcome = state.outcome;
        if (outcome != null) {
          return MoveAccepted(
            state.copyWith(phase: WerewolfPhase.gameOver, winner: outcome),
          );
        }
        return MoveAccepted(state.copyWith(phase: WerewolfPhase.dayVote));

      case LynchVote(:final voterId, :final accusedId):
        if (state.phase != WerewolfPhase.dayVote) {
          return const MoveRejected('The village is not voting');
        }
        if (!state.isAlive(voterId)) {
          return const MoveRejected('The dead do not vote');
        }
        if (!state.isAlive(accusedId)) {
          return const MoveRejected('That player is already dead');
        }
        if (voterId == accusedId) {
          return const MoveRejected('You cannot vote for yourself');
        }
        if (state.dayVotes.containsKey(voterId)) {
          return const MoveRejected('You have already voted');
        }

        final votes = {...state.dayVotes, voterId: accusedId};
        final next = state.copyWith(dayVotes: votes);

        if (!next.allVillageVoted) return MoveAccepted(next);

        final lynched = next.lynchChoice;
        return MoveAccepted(
          next.copyWith(
            phase: WerewolfPhase.dayResult,
            alive: lynched == null
                ? next.alive
                : ({...next.alive}..remove(lynched)),
            lastLynched: lynched,
          ),
        );

      case AcknowledgeLynch():
        if (state.phase != WerewolfPhase.dayResult) {
          return const MoveRejected('Nothing has been decided yet');
        }

        final outcome = state.outcome;
        if (outcome != null) {
          return MoveAccepted(
            state.copyWith(phase: WerewolfPhase.gameOver, winner: outcome),
          );
        }

        return MoveAccepted(
          state.copyWith(
            phase: WerewolfPhase.nightWolves,
            nightNumber: state.nightNumber + 1,
            dayVotes: const {},
            lastLynched: null,
            lastNightDeaths: const [],
            clearNightActions: true,
          ),
        );
    }
  }

  /// After the wolves have chosen: wake whoever is left, or resolve.
  WerewolfState _afterWolves(WerewolfState state) {
    if (state.seerAlive) {
      return state.copyWith(phase: WerewolfPhase.nightSeer);
    }
    if (state.doctorAlive) {
      return state.copyWith(phase: WerewolfPhase.nightDoctor);
    }
    return _resolveNight(state);
  }

  WerewolfState _afterSeer(WerewolfState state) {
    if (state.doctorAlive) {
      return state.copyWith(phase: WerewolfPhase.nightDoctor);
    }
    return _resolveNight(state);
  }

  /// Work out who actually died and move to morning.
  WerewolfState _resolveNight(WerewolfState state) {
    final victim = state.wolfChoice;
    final saved = victim != null && victim == state.doctorTarget;

    final deaths = <PlayerId>[if (victim != null && !saved) victim];

    return state.copyWith(
      phase: WerewolfPhase.dayAnnounce,
      alive: deaths.isEmpty
          ? state.alive
          : ({...state.alive}..removeAll(deaths)),
      lastNightDeaths: deaths,
      previousDoctorTarget: state.doctorTarget,
    );
  }

  @override
  WerewolfView viewFor(WerewolfState state, PlayerId viewer) {
    final isWolf = state.roleOf(viewer) == WerewolfRole.werewolf;
    final isSeer = viewer == state.seerId;
    final over = state.phase == WerewolfPhase.gameOver;
    final showTally = state.phase == WerewolfPhase.dayResult || over;

    return WerewolfView(
      phase: state.phase,
      nightNumber: state.nightNumber,

      // Your role, and nobody else's.
      yourRole: state.roleOf(viewer),

      // Wolves know each other from the first night — that shared knowledge is
      // their entire advantage. Everyone else gets null, not an empty list:
      // an empty list would say "there are no other wolves", which is a lie.
      fellowWolves: isWolf
          ? state.allWolves.where((id) => id != viewer).toList()
          : null,

      // The seer's notebook. Nobody else has one.
      yourFindings: isSeer ? state.seerFindings : null,

      livingPlayers: state.livingPlayers,
      deadPlayers: state.playerOrder.where((id) => !state.isAlive(id)).toList(),
      lastNightDeaths: state.lastNightDeaths,
      lastLynched: state.lastLynched,
      // A lynched player's role is always revealed — that information is what
      // the village plays on.
      lastLynchedRole: state.lastLynched == null
          ? null
          : state.roleOf(state.lastLynched!),
      votesCast: state.dayVotes.length,
      dayTally: showTally ? state.dayTally : null,
      totalPlayers: state.playerOrder.length,
      wolfCount: state.allWolves.length,

      winner: over ? state.winner : null,
      allRoles: over ? state.roles : null,
    );
  }

  @override
  bool isComplete(WerewolfState state) => state.phase == WerewolfPhase.gameOver;

  @override
  Map<PlayerId, int> roundScores(WerewolfState state) {
    if (!isComplete(state)) return const {};

    final wolvesWon = state.winner == WerewolfWinner.wolves;

    // Everyone on the winning side scores, dead or alive. Being eaten on night
    // one shouldn't cost you the game your team went on to win.
    return {
      for (final id in state.playerOrder)
        if ((state.roleOf(id) == WerewolfRole.werewolf) == wolvesWon)
          id: kWinnerPoints,
    };
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(WerewolfState state, WerewolfMove move) =>
      switch (move) {
        MarkRoleSeen(:final playerId) => AuthoredBy(playerId),
        WolfNominate(:final wolfId) => AuthoredBy(wolfId),
        LynchVote(:final voterId) => AuthoredBy(voterId),
        // These two name their *target*, so the sender has to come from the
        // roles. A forged seer inspection would hand over the whole game.
        SeerInspect() => _soleHolder(state, WerewolfRole.seer),
        DoctorProtect() => _soleHolder(state, WerewolfRole.doctor),
        AcknowledgeDay() => const HostOnly(),
        AcknowledgeLynch() => const HostOnly(),
      };

  /// The one living player with [role], or [AnyPlayer] if that role is dead or
  /// was never dealt — in which case [applyMove] refuses the move anyway.
  MoveAuthority _soleHolder(WerewolfState state, WerewolfRole role) {
    for (final entry in state.roles.entries) {
      if (entry.value == role && state.alive.contains(entry.key)) {
        return AuthoredBy(entry.key);
      }
    }
    return const AnyPlayer();
  }

  @override
  Map<String, Object?> moveToJson(WerewolfMove move) => switch (move) {
    MarkRoleSeen(:final playerId) => {'type': 'roleSeen', 'playerId': playerId},
    WolfNominate(:final wolfId, :final targetId) => {
      'type': 'wolfNominate',
      'wolfId': wolfId,
      'targetId': targetId,
    },
    SeerInspect(:final targetId) => {
      'type': 'seerInspect',
      'targetId': targetId,
    },
    DoctorProtect(:final targetId) => {
      'type': 'doctorProtect',
      'targetId': targetId,
    },
    AcknowledgeDay() => {'type': 'ackDay'},
    LynchVote(:final voterId, :final accusedId) => {
      'type': 'lynchVote',
      'voterId': voterId,
      'accusedId': accusedId,
    },
    AcknowledgeLynch() => {'type': 'ackLynch'},
  };

  @override
  WerewolfMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'roleSeen' => MarkRoleSeen(json['playerId']! as PlayerId),
        'wolfNominate' => WolfNominate(
          wolfId: json['wolfId']! as PlayerId,
          targetId: json['targetId']! as PlayerId,
        ),
        'seerInspect' => SeerInspect(json['targetId']! as PlayerId),
        'doctorProtect' => DoctorProtect(json['targetId']! as PlayerId),
        'ackDay' => const AcknowledgeDay(),
        'lynchVote' => LynchVote(
          voterId: json['voterId']! as PlayerId,
          accusedId: json['accusedId']! as PlayerId,
        ),
        'ackLynch' => const AcknowledgeLynch(),
        final unknown => throw ArgumentError(
          'Unknown Werewolf move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(WerewolfView view) => {
    'phase': view.phase.name,
    'nightNumber': view.nightNumber,
    'yourRole': view.yourRole.name,
    'fellowWolves': view.fellowWolves,
    'yourFindings': view.yourFindings,
    'livingPlayers': view.livingPlayers,
    'deadPlayers': view.deadPlayers,
    'lastNightDeaths': view.lastNightDeaths,
    'lastLynched': view.lastLynched,
    'lastLynchedRole': view.lastLynchedRole?.name,
    'votesCast': view.votesCast,
    'dayTally': view.dayTally,
    'totalPlayers': view.totalPlayers,
    'wolfCount': view.wolfCount,
    'winner': view.winner?.name,
    'allRoles': view.allRoles?.map((k, v) => MapEntry(k, v.name)),
  };

  @override
  WerewolfView viewFromJson(Map<String, Object?> json) => WerewolfView(
    phase: WerewolfPhase.values.byName(json['phase']! as String),
    nightNumber: json['nightNumber']! as int,
    yourRole: WerewolfRole.values.byName(json['yourRole']! as String),
    fellowWolves: (json['fellowWolves'] as List?)?.cast<PlayerId>(),
    yourFindings: (json['yourFindings'] as Map?)?.cast<PlayerId, bool>(),
    livingPlayers: (json['livingPlayers']! as List).cast<PlayerId>(),
    deadPlayers: (json['deadPlayers']! as List).cast<PlayerId>(),
    lastNightDeaths: (json['lastNightDeaths']! as List).cast<PlayerId>(),
    lastLynched: json['lastLynched'] as PlayerId?,
    lastLynchedRole: json['lastLynchedRole'] == null
        ? null
        : WerewolfRole.values.byName(json['lastLynchedRole']! as String),
    votesCast: json['votesCast']! as int,
    dayTally: (json['dayTally'] as Map?)?.cast<PlayerId, int>(),
    totalPlayers: json['totalPlayers']! as int,
    wolfCount: json['wolfCount']! as int,
    winner: json['winner'] == null
        ? null
        : WerewolfWinner.values.byName(json['winner']! as String),
    allRoles: (json['allRoles'] as Map?)?.map(
      (k, v) =>
          MapEntry(k as PlayerId, WerewolfRole.values.byName(v as String)),
    ),
  );
}
