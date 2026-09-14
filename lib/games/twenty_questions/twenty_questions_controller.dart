import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'twenty_questions_engine.dart';
import 'twenty_questions_state.dart';

class TwentyQuestionsController
    extends
        GameController<
          TwentyQuestionsState,
          TwentyQuestionsMove,
          TwentyQuestionsView
        > {
  TwentyQuestionsController({required super.setup})
    : super(engine: const TwentyQuestionsEngine());

  TwentyQuestionsPhase get phase => state.phase;

  PlayerId get knowerId => state.knowerId;

  /// Everyone racing to guess — the candidate list when the knower says who
  /// got it.
  List<Player> get guessers =>
      players.where((p) => p.id != state.knowerId).toList();
}
