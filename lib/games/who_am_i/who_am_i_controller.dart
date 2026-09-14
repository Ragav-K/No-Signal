import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'who_am_i_engine.dart';
import 'who_am_i_state.dart';

class WhoAmIController
    extends GameController<WhoAmIState, WhoAmIMove, WhoAmIView> {
  WhoAmIController({required super.setup})
    : super(engine: const WhoAmIEngine());

  WhoAmIPhase get phase => state.phase;

  PlayerId get guesserId => state.guesserId;

  /// Someone who can see the secret. Used as the viewer when the screen needs
  /// to render the secret during the reveal — the guesser's view would
  /// correctly contain nothing.
  PlayerId get aKnowerId => state.knowers.first;
}
