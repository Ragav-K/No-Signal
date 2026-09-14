import '../../shell/game_controller.dart';
import 'would_you_rather_engine.dart';
import 'would_you_rather_state.dart';

class WouldYouRatherController
    extends
        GameController<
          WouldYouRatherState,
          WouldYouRatherMove,
          WouldYouRatherView
        > {
  WouldYouRatherController({required super.setup})
    : super(engine: const WouldYouRatherEngine());

  WouldYouRatherPhase get phase => state.phase;
}
