import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'crazy_eights_engine.dart';
import 'crazy_eights_state.dart';

/// Crazy Eights' controller.
///
/// Thin, same as [UnoController] and for the same reason: the raw state is
/// every card in every hand, and there is deliberately no way to reach it
/// from here — only [viewFor], inherited from [GameController].
class CrazyEightsController
    extends GameController<CrazyEightsState, CrazyEightsMove, CrazyEightsView> {
  CrazyEightsController({required super.setup})
    : super(engine: const CrazyEightsEngine());

  /// Whose turn it is. Safe to expose: it is already in every player's view,
  /// and the pass-and-play screen needs it to know who to hand the phone to.
  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.phase == CrazyEightsPhase.finished;

  /// Who went out, or null while the round is still running.
  PlayerId? get winnerId => state.winnerId;
}
