import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'imposter_engine.dart';
import 'imposter_state.dart';

/// Imposter's controller.
///
/// Everything generic — the single [submit] path, the filtered [viewFor], the
/// deliberate absence of a raw-state getter — now lives in [GameController].
/// What's left here is only what's specific to Imposter: whose turn it is to
/// look at the phone, and which phase is active.
class ImposterController
    extends GameController<ImposterState, ImposterMove, ImposterView> {
  ImposterController({required super.setup})
    : super(engine: const ImposterEngine());

  /// Safe to expose: the phase is identical in every player's view, and the
  /// screen needs it to pick a panel.
  ImposterPhase get phase => state.phase;

  /// Who still needs to see their word, or null when everyone has.
  PlayerId? get nextToReveal {
    for (final id in state.playerOrder) {
      if (!state.revealed.contains(id)) return id;
    }
    return null;
  }

  /// Who still needs to vote, or null when everyone has.
  ///
  /// Collected in clue order rather than roster order, purely so the phone
  /// travels the same way round the circle both times.
  PlayerId? get nextToVote {
    for (final id in state.clueOrder) {
      if (!state.votes.containsKey(id)) return id;
    }
    return null;
  }
}
