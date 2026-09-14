import '../../shell/game_controller.dart';
import 'most_likely_to_engine.dart';
import 'most_likely_to_state.dart';

class MostLikelyToController
    extends GameController<MostLikelyToState, MostLikelyToMove, MostLikelyToView> {
  MostLikelyToController({required super.setup})
    : super(engine: const MostLikelyToEngine());

  MostLikelyToPhase get phase => state.phase;
}
