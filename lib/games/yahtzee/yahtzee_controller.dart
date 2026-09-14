import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'yahtzee_engine.dart';
import 'yahtzee_state.dart';

/// Yahtzee's controller.
///
/// The one genuinely secret thing is `seed` plus `rollCount` — together they
/// predict every future roll, so they stay behind [viewFor] like any other
/// secret, exactly as in Ludo.
class YahtzeeController
    extends GameController<YahtzeeState, YahtzeeMove, YahtzeeView> {
  YahtzeeController({required super.setup})
    : super(engine: const YahtzeeEngine());

  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.isFinished;
}
