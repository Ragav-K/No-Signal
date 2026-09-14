import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'charades_engine.dart';
import 'charades_state.dart';

class CharadesController
    extends GameController<CharadesState, CharadesMove, CharadesView> {
  CharadesController({required super.setup})
    : super(engine: const CharadesEngine());

  CharadesPhase get phase => state.phase;

  PlayerId get holderId => state.holderId;
}
