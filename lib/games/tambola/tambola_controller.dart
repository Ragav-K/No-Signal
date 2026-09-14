import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'tambola_engine.dart';
import 'tambola_state.dart';

/// Tambola's controller.
///
/// The raw state holds every player's ticket and the order of the whole bag.
/// Both are exactly what nobody may see, and [viewFor] is the only way out.
class TambolaController
    extends GameController<TambolaState, TambolaMove, TambolaView> {
  TambolaController({required super.setup})
    : super(engine: const TambolaEngine());

  PlayerId get callerId => state.callerId;
  bool get isFinished => state.isFinished;
  PlayerId? get winnerId => state.winnerId;
}
