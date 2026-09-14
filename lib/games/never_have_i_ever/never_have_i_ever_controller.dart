import '../../shell/game_controller.dart';
import 'never_have_i_ever_engine.dart';
import 'never_have_i_ever_state.dart';

class NeverHaveIEverController
    extends
        GameController<
          NeverHaveIEverState,
          NeverHaveIEverMove,
          NeverHaveIEverView
        > {
  NeverHaveIEverController({required super.setup})
    : super(engine: const NeverHaveIEverEngine());

  NeverHaveIEverPhase get phase => state.phase;
}
