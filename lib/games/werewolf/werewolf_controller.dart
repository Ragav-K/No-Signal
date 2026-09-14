import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'werewolf_engine.dart';
import 'werewolf_state.dart';

class WerewolfController
    extends GameController<WerewolfState, WerewolfMove, WerewolfView> {
  WerewolfController({required super.setup})
    : super(engine: const WerewolfEngine());

  WerewolfPhase get phase => state.phase;

  int get nightNumber => state.nightNumber;

  /// Who still needs to see their role.
  PlayerId? get nextToReveal {
    for (final id in state.playerOrder) {
      if (!state.revealed.contains(id)) return id;
    }
    return null;
  }

  /// Which wolf the phone should go to next tonight.
  PlayerId? get nextWolfToChoose {
    for (final id in state.livingWolves) {
      if (!state.wolfVotes.containsKey(id)) return id;
    }
    return null;
  }

  /// Who still needs to cast a lynch vote.
  PlayerId? get nextToVote {
    for (final id in state.livingPlayers) {
      if (!state.dayVotes.containsKey(id)) return id;
    }
    return null;
  }

  PlayerId? get seerId => state.seerId;
  PlayerId? get doctorId => state.doctorId;

  List<Player> get livingPlayers =>
      players.where((p) => state.isAlive(p.id)).toList();

  /// Living players who are not wolves — the wolves' menu.
  List<Player> get livingPrey => players
      .where(
        (p) =>
            state.isAlive(p.id) && state.roleOf(p.id) != WerewolfRole.werewolf,
      )
      .toList();

  /// Who the doctor may not protect again tonight.
  PlayerId? get lastProtected => state.previousDoctorTarget;
}
