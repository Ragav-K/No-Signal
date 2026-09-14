import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'snakes_engine.dart';
import 'snakes_state.dart';

/// Snakes and Ladders' controller.
///
/// Nothing on the board is secret; the seed and the throw counter behind
/// [viewFor] are.
class SnakesController
    extends GameController<SnakesState, SnakesMove, SnakesView> {
  SnakesController({required super.setup})
    : super(engine: const SnakesEngine());

  PlayerId get currentPlayer => state.currentPlayer;
  bool get isFinished => state.isFinished;
  PlayerId? get winnerId => state.winnerId;
}
