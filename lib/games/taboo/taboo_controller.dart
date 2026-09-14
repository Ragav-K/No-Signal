import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'taboo_engine.dart';
import 'taboo_state.dart';

class TabooController extends GameController<TabooState, TabooMove, TabooView> {
  TabooController({required super.setup}) : super(engine: const TabooEngine());

  TabooPhase get phase => state.phase;

  TabooTeam get currentTeam => state.currentTeam;

  PlayerId get clueGiverId => state.clueGiverId;

  int get scoreA => state.scoreA;
  int get scoreB => state.scoreB;
}
