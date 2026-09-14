import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'rummy_engine.dart';
import 'rummy_state.dart';

/// Rummy's controller.
///
/// As with UNO, the important thing here is what is missing. The raw state is
/// six hands and the order of a hundred-odd cards; the only way out of it is
/// [viewFor].
class RummyController extends GameController<RummyState, RummyMove, RummyView> {
  RummyController({required super.setup}) : super(engine: const RummyEngine());

  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.phase == RummyPhase.finished;

  PlayerId? get winnerId => state.winnerId;
}
