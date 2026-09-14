import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'pictionary_engine.dart';
import 'pictionary_state.dart';

class PictionaryController
    extends GameController<PictionaryState, PictionaryMove, PictionaryView> {
  PictionaryController({required super.setup})
    : super(engine: const PictionaryEngine());

  PictionaryPhase get phase => state.phase;

  PlayerId get drawerId => state.drawerId;

  /// Everyone who could have shouted the answer.
  List<Player> get guessers =>
      players.where((p) => p.id != state.drawerId).toList();

  /// A seat that is *not* allowed to see the word — used to render the drawing
  /// screen through a view that genuinely has no word in it.
  PlayerId get aGuesserId => guessers.first.id;
}
