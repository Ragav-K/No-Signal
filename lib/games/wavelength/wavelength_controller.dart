import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'wavelength_engine.dart';
import 'wavelength_state.dart';

class WavelengthController
    extends GameController<WavelengthState, WavelengthMove, WavelengthView> {
  WavelengthController({required super.setup})
    : super(engine: const WavelengthEngine());

  WavelengthPhase get phase => state.phase;

  PlayerId get clueGiverId => state.clueGiverId;

  /// Anyone who is not the clue-giver — used to render the guessing screen
  /// through a view that genuinely has no target in it.
  PlayerId get aGuesserId =>
      players.firstWhere((p) => p.id != state.clueGiverId).id;
}
