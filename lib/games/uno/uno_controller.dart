import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'uno_engine.dart';
import 'uno_state.dart';

/// UNO's controller.
///
/// Note how little is here. Everything that matters — the single [submit]
/// path, the per-player [viewFor], the absence of any way to read the raw
/// state — is inherited, and for UNO that absence is doing more work than in
/// any game so far: the raw state is every card in every hand. A `get state`
/// on this class would put four people's hands one dot away from the widget
/// tree.
class UnoController extends GameController<UnoState, UnoMove, UnoView> {
  UnoController({required super.setup}) : super(engine: const UnoEngine());

  /// Whose turn it is.
  ///
  /// Safe to expose: it is in every player's view already, and the
  /// pass-and-play screen needs it to know who to hand the phone to.
  PlayerId get currentPlayer => state.currentPlayer;

  bool get isFinished => state.phase == UnoPhase.finished;

  /// Who went out, or null while the round is still running.
  PlayerId? get winnerId => state.winnerId;
}
