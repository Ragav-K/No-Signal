import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'spyfall_engine.dart';
import 'spyfall_state.dart';

/// Spyfall's controller — thirty lines, because [GameController] already does
/// the work. This is the evidence that the Step 3 extraction was the right
/// call: a new game now costs an engine and a screen, not a fourth copy of the
/// same state plumbing.
class SpyfallController
    extends GameController<SpyfallState, SpyfallMove, SpyfallView> {
  SpyfallController({required super.setup})
    : super(engine: const SpyfallEngine());

  SpyfallPhase get phase => state.phase;

  PlayerId? get nextToReveal {
    for (final id in state.playerOrder) {
      if (!state.revealed.contains(id)) return id;
    }
    return null;
  }

  PlayerId? get nextToVote {
    for (final id in state.questionOrder) {
      if (!state.votes.containsKey(id)) return id;
    }
    return null;
  }

  /// Who has to make the final guess. Only meaningful in the spyGuess phase —
  /// and by then the spy's identity is public anyway, since the table just
  /// voted them out.
  PlayerId get caughtSpyId => state.spyId;
}
