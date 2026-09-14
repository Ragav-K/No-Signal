import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'scattergories_engine.dart';
import 'scattergories_state.dart';

class ScattergoriesController
    extends
        GameController<ScattergoriesState, ScattergoriesMove, ScattergoriesView> {
  ScattergoriesController({required super.setup})
    : super(engine: const ScattergoriesEngine());

  ScattergoriesPhase get phase => state.phase;

  int get round => state.round;

  PlayerId get currentWriter => state.currentWriter;

  bool submitAnswers(PlayerId playerId, List<String> answers) =>
      submit(SubmitAnswers(playerId, answers));

  bool nextRound() => submit(const NextRound());
}
