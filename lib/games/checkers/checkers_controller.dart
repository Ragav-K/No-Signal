import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'checkers_engine.dart';
import 'checkers_state.dart';

/// Checkers' controller. Thin on purpose — there is no secret to keep behind
/// [viewFor] the way Ludo's dice seed is; a checkers board has nothing to
/// hide from either player, so this class exists mostly to give the screen
/// a couple of convenient getters.
class CheckersController extends GameController<CheckersState, CheckersMove, CheckersView> {
  CheckersController({required super.setup}) : super(engine: const CheckersEngine());

  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.isFinished;

  PlayerId? get winnerId => state.winnerId;
}
