import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'dots_and_boxes_engine.dart';
import 'dots_and_boxes_state.dart';

/// Dots and Boxes's controller.
///
/// Thin, like Ludo's — there is no secret to keep behind [viewFor] here (no
/// dice, nothing hidden), so this exists mainly to expose the few
/// game-specific facts the screen wants without reaching into private state.
class DotsAndBoxesController
    extends
        GameController<DotsAndBoxesState, DotsAndBoxesMove, DotsAndBoxesView> {
  DotsAndBoxesController({required super.setup})
    : super(engine: const DotsAndBoxesEngine());

  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.isFinished;

  PlayerId? get winnerId => state.winnerId;
}
