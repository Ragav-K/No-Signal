import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'ludo_engine.dart';
import 'ludo_state.dart';

/// Ludo's controller.
///
/// The one thing genuinely worth keeping private here is the pair of numbers
/// that make up the dice — `seed` and `rollCount`. Anybody holding both can
/// compute every roll for the rest of the round before it happens, so they
/// stay behind [viewFor] like any other secret.
class LudoController extends GameController<LudoState, LudoMove, LudoView> {
  LudoController({required super.setup}) : super(engine: const LudoEngine());

  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.isFinished;

  PlayerId? get winnerId => state.winnerId;
}
