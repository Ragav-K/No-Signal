// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum WerewolfRole {
  /// Kills one player each night. Knows the other wolves.
  werewolf,

  /// Inspects one player each night and learns whether they are a wolf.
  seer,

  /// Protects one player each night. Cannot protect the same person twice
  /// running, or the game stalls into an unkillable target.
  doctor,

  /// No night power. Talks, argues, votes.
  villager,
}

enum WerewolfPhase {
  /// Phone goes round; each player sees their role.
  reveal,

  /// Wolves wake and choose. The phone visits each living wolf.
  nightWolves,

  /// The seer wakes and inspects one player.
  nightSeer,

  /// The doctor wakes and protects one player.
  nightDoctor,

  /// The phone narrates who died overnight.
  dayAnnounce,

  /// The village argues and votes someone out.
  dayVote,

  /// The lynched player's role is revealed.
  dayResult,

  gameOver,
}

enum WerewolfWinner { village, wolves }

/// The complete truth about a game.
///
/// The biggest state in the app, and the one where architecture rule #3 is
/// load-bearing rather than decorative: nearly everything here is a secret
/// from somebody. Roles, the wolves' identities, the seer's findings, who the
/// wolves picked before the doctor's save resolves — each has a different
/// audience, and getting any of them wrong ruins the game silently.
class WerewolfState {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, WerewolfRole> roles;
  final Set<PlayerId> alive;
  final Set<PlayerId> revealed;

  final int nightNumber;
  final WerewolfPhase phase;

  /// This night's wolf nominations: wolf -> victim.
  final Map<PlayerId, PlayerId> wolfVotes;

  final PlayerId? seerTarget;
  final PlayerId? doctorTarget;

  /// Who the doctor saved last night, so they can't repeat it.
  final PlayerId? previousDoctorTarget;

  /// Everything the seer has learned: target -> is a wolf.
  final Map<PlayerId, bool> seerFindings;

  /// Who died in the night just narrated. Empty when the doctor got there
  /// first, which is a real and satisfying outcome.
  final List<PlayerId> lastNightDeaths;

  /// Today's lynch votes: voter -> accused.
  final Map<PlayerId, PlayerId> dayVotes;

  final PlayerId? lastLynched;
  final WerewolfWinner? winner;

  const WerewolfState({
    required this.playerOrder,
    required this.roles,
    required this.alive,
    required this.revealed,
    required this.nightNumber,
    required this.phase,
    required this.wolfVotes,
    required this.seerFindings,
    required this.lastNightDeaths,
    required this.dayVotes,
    this.seerTarget,
    this.doctorTarget,
    this.previousDoctorTarget,
    this.lastLynched,
    this.winner,
  });

  WerewolfState copyWith({
    Set<PlayerId>? alive,
    Set<PlayerId>? revealed,
    int? nightNumber,
    WerewolfPhase? phase,
    Map<PlayerId, PlayerId>? wolfVotes,
    PlayerId? seerTarget,
    PlayerId? doctorTarget,
    PlayerId? previousDoctorTarget,
    Map<PlayerId, bool>? seerFindings,
    List<PlayerId>? lastNightDeaths,
    Map<PlayerId, PlayerId>? dayVotes,
    PlayerId? lastLynched,
    WerewolfWinner? winner,
    bool clearNightActions = false,
  }) => WerewolfState(
    playerOrder: playerOrder,
    roles: roles,
    alive: alive ?? this.alive,
    revealed: revealed ?? this.revealed,
    nightNumber: nightNumber ?? this.nightNumber,
    phase: phase ?? this.phase,
    wolfVotes: clearNightActions ? const {} : (wolfVotes ?? this.wolfVotes),
    seerTarget: clearNightActions ? null : (seerTarget ?? this.seerTarget),
    doctorTarget: clearNightActions
        ? null
        : (doctorTarget ?? this.doctorTarget),
    previousDoctorTarget: previousDoctorTarget ?? this.previousDoctorTarget,
    seerFindings: seerFindings ?? this.seerFindings,
    lastNightDeaths: lastNightDeaths ?? this.lastNightDeaths,
    dayVotes: dayVotes ?? this.dayVotes,
    lastLynched: lastLynched ?? this.lastLynched,
    winner: winner ?? this.winner,
  );

  WerewolfRole roleOf(PlayerId id) => roles[id] ?? WerewolfRole.villager;

  bool isAlive(PlayerId id) => alive.contains(id);

  List<PlayerId> get livingPlayers =>
      playerOrder.where(alive.contains).toList();

  List<PlayerId> playersWithRole(WerewolfRole role) =>
      playerOrder.where((id) => roleOf(id) == role).toList();

  List<PlayerId> get allWolves => playersWithRole(WerewolfRole.werewolf);

  List<PlayerId> get livingWolves => allWolves.where(alive.contains).toList();

  List<PlayerId> get livingVillagers =>
      livingPlayers.where((id) => roleOf(id) != WerewolfRole.werewolf).toList();

  PlayerId? get seerId {
    final seers = playersWithRole(WerewolfRole.seer);
    return seers.isEmpty ? null : seers.first;
  }

  PlayerId? get doctorId {
    final doctors = playersWithRole(WerewolfRole.doctor);
    return doctors.isEmpty ? null : doctors.first;
  }

  bool get seerAlive => seerId != null && isAlive(seerId!);
  bool get doctorAlive => doctorId != null && isAlive(doctorId!);

  bool get allWolvesVoted =>
      livingWolves.every((id) => wolfVotes.containsKey(id));

  bool get allVillageVoted =>
      livingPlayers.every((id) => dayVotes.containsKey(id));

  /// The wolves' pick: plurality of nominations.
  ///
  /// Ties are broken by roster order rather than randomly, so the outcome
  /// stays a pure function of the moves played. A `Random` here would make the
  /// same game replay differently, which breaks the Step 9 host/client
  /// agreement for no gameplay benefit.
  PlayerId? get wolfChoice {
    if (wolfVotes.isEmpty) return null;

    final tally = <PlayerId, int>{};
    for (final target in wolfVotes.values) {
      tally[target] = (tally[target] ?? 0) + 1;
    }

    var best = 0;
    PlayerId? pick;
    for (final id in playerOrder) {
      final count = tally[id] ?? 0;
      if (count > best) {
        best = count;
        pick = id;
      }
    }
    return pick;
  }

  Map<PlayerId, int> get dayTally {
    final tally = <PlayerId, int>{};
    for (final accused in dayVotes.values) {
      tally[accused] = (tally[accused] ?? 0) + 1;
    }
    return tally;
  }

  /// Plurality, or null on a tie — a hung village lynches nobody.
  PlayerId? get lynchChoice {
    final tally = dayTally;
    if (tally.isEmpty) return null;

    var best = -1;
    PlayerId? leader;
    var tied = false;

    tally.forEach((id, count) {
      if (count > best) {
        best = count;
        leader = id;
        tied = false;
      } else if (count == best) {
        tied = true;
      }
    });

    return tied ? null : leader;
  }

  /// Who has won, or null if the game continues.
  ///
  /// Wolves win on parity, not on wiping everyone out: once they equal the
  /// villagers they can never be out-voted, so playing it out is just a
  /// formality nobody enjoys.
  WerewolfWinner? get outcome {
    if (livingWolves.isEmpty) return WerewolfWinner.village;
    if (livingWolves.length >= livingVillagers.length) {
      return WerewolfWinner.wolves;
    }
    return null;
  }
}

sealed class WerewolfMove {
  const WerewolfMove();
}

final class MarkRoleSeen extends WerewolfMove {
  final PlayerId playerId;
  const MarkRoleSeen(this.playerId);
}

final class WolfNominate extends WerewolfMove {
  final PlayerId wolfId;
  final PlayerId targetId;
  const WolfNominate({required this.wolfId, required this.targetId});
}

final class SeerInspect extends WerewolfMove {
  final PlayerId targetId;
  const SeerInspect(this.targetId);
}

final class DoctorProtect extends WerewolfMove {
  final PlayerId targetId;
  const DoctorProtect(this.targetId);
}

/// The group has read the night's news; move on.
final class AcknowledgeDay extends WerewolfMove {
  const AcknowledgeDay();
}

final class LynchVote extends WerewolfMove {
  final PlayerId voterId;
  final PlayerId accusedId;
  const LynchVote({required this.voterId, required this.accusedId});
}

/// The lynch result has been read out; night falls again.
final class AcknowledgeLynch extends WerewolfMove {
  const AcknowledgeLynch();
}

/// What one player may know.
class WerewolfView {
  final WerewolfPhase phase;
  final int nightNumber;

  /// Your own role. Everyone gets exactly one.
  final WerewolfRole yourRole;

  /// The other wolves — **only** if you are one. Null otherwise.
  final List<PlayerId>? fellowWolves;

  /// Everything you have inspected — **only** if you are the seer.
  final Map<PlayerId, bool>? yourFindings;

  // Public information.
  final List<PlayerId> livingPlayers;
  final List<PlayerId> deadPlayers;
  final List<PlayerId> lastNightDeaths;
  final PlayerId? lastLynched;

  /// The lynched player's role, revealed publicly after the vote.
  final WerewolfRole? lastLynchedRole;

  /// How many living players have voted today. A count, not a breakdown —
  /// knowing *that* five people have voted is fine; knowing *who they picked*
  /// would wreck the simultaneous reveal, so [dayTally] stays null until the
  /// votes are in.
  final int votesCast;

  final Map<PlayerId, int>? dayTally;
  final int totalPlayers;
  final int wolfCount;

  // --- Only populated once phase == gameOver ---
  final WerewolfWinner? winner;
  final Map<PlayerId, WerewolfRole>? allRoles;

  const WerewolfView({
    required this.phase,
    required this.nightNumber,
    required this.yourRole,
    required this.livingPlayers,
    required this.deadPlayers,
    required this.lastNightDeaths,
    required this.votesCast,
    required this.totalPlayers,
    required this.wolfCount,
    this.fellowWolves,
    this.yourFindings,
    this.lastLynched,
    this.lastLynchedRole,
    this.dayTally,
    this.winner,
    this.allRoles,
  });
}
