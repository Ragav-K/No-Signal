import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'higher_or_lower_engine.dart';
import 'higher_or_lower_state.dart';

/// Higher or Lower's controller.
///
/// The one thing worth keeping private here is the deck itself — [seed]
/// determines every card yet to be revealed, so it stays behind [viewFor]
/// like any other secret.
class HigherOrLowerController
    extends
        GameController<HigherOrLowerState, HigherOrLowerMove, HigherOrLowerView> {
  HigherOrLowerController({required super.setup})
    : super(engine: const HigherOrLowerEngine());

  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.isFinished;
}
