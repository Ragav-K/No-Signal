import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'connect_four_engine.dart';
import 'connect_four_state.dart';

/// Connect Four's controller.
///
/// Thin on purpose — there is nothing to keep secret in this game (no seed,
/// no hidden hand), so unlike [LudoController] this class exists purely for
/// the same convenience getters every screen wants.
class ConnectFourController
    extends GameController<ConnectFourState, ConnectFourMove, ConnectFourView> {
  ConnectFourController({required super.setup})
    : super(engine: const ConnectFourEngine());

  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.isFinished;

  PlayerId? get winnerId => state.winnerId;

  bool get isDraw => state.isDraw;
}
