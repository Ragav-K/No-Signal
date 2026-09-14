import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'go_fish_engine.dart';
import 'go_fish_state.dart';

/// Go Fish's controller. Thin, like every other game's — everything that
/// matters is inherited from [GameController]: the single [submit] path, the
/// per-player [viewFor], and no way for a widget to read a raw hand that
/// isn't its own.
class GoFishController extends GameController<GoFishState, AskForRank, GoFishView> {
  GoFishController({required super.setup}) : super(engine: const GoFishEngine());

  /// Whose turn it is. Safe to expose — it's in every player's view already,
  /// and the pass-and-play screen needs it to know who to hand the phone to.
  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.phase == GoFishPhase.finished;

  /// Who won, once the round is over. More than one id means a tie.
  List<PlayerId> get winnerIds => state.winnerIds;
}
