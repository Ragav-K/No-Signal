import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'blackjack_engine.dart';
import 'blackjack_state.dart';

/// Blackjack's controller.
///
/// Thin, like [LudoController] — the deck order and everybody's hand are
/// already safe to expose through [viewFor] alone (see [BlackjackView]'s doc
/// comment), so there is no extra secret this layer needs to guard.
class BlackjackController
    extends GameController<BlackjackState, BlackjackMove, BlackjackView> {
  BlackjackController({required super.setup})
    : super(engine: const BlackjackEngine());

  PlayerId? get currentPlayer => state.currentPlayer;

  bool get isFinished => state.isFinished;
}
