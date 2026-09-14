import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'truth_or_dare_engine.dart';
import 'truth_or_dare_state.dart';

class TruthOrDareController
    extends GameController<TruthOrDareState, TruthOrDareMove, TruthOrDareView> {
  TruthOrDareController({required super.setup})
    : super(engine: const TruthOrDareEngine());

  TruthOrDarePhase get phase => state.phase;

  PlayerId get currentPlayer => state.currentPlayer;
}
