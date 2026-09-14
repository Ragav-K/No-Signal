import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'battleship_engine.dart';
import 'battleship_state.dart';

/// Battleship's controller — a thin wrapper, as usual. All the interesting
/// logic lives in [BattleshipEngine]; this exists only to expose a couple of
/// game-specific conveniences the screen needs (whose turn it is, who still
/// has ships left to place) without reaching into private state.
class BattleshipController
    extends GameController<BattleshipState, BattleshipMove, BattleshipView> {
  BattleshipController({required super.setup})
    : super(engine: const BattleshipEngine());

  BattleshipPhase get phase => state.phase;

  PlayerId get currentTurn => state.currentTurn;

  /// The next player who still has ships left to place, in roster order, or
  /// null once both fleets are down.
  PlayerId? get nextToPlace {
    for (final id in state.playerOrder) {
      if (!state.boards[id]!.fleetComplete) return id;
    }
    return null;
  }

  /// The next ship (by index) [playerId] has not yet placed, in fleet order.
  int? nextShipToPlace(PlayerId playerId) {
    final placed = state.boards[playerId]!.ships.map((s) => s.shipIndex).toSet();
    for (var i = 0; i < kBattleshipFleetLengths.length; i++) {
      if (!placed.contains(i)) return i;
    }
    return null;
  }
}
