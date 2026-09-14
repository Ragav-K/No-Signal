import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'bomb_pass_engine.dart';
import 'bomb_pass_state.dart';

class BombPassController
    extends GameController<BombPassState, BombPassMove, BombPassView> {
  BombPassController({required super.setup})
    : super(engine: const BombPassEngine());

  BombPassPhase get phase => state.phase;

  /// The seat trusted with the fuse. The screen reads *this* player's view to
  /// get the countdown; every other view has null there.
  PlayerId get timekeeperId => state.timekeeperId;
}
