import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'bluff_trivia_engine.dart';
import 'bluff_trivia_state.dart';

/// Bluff Trivia's controller.
///
/// Everything generic — the single [submit] path, the filtered [viewFor],
/// the deliberate absence of a raw-state getter — lives in [GameController].
/// What's left here is only what's specific to Bluff Trivia: whose turn it
/// is to submit or vote, and which phase is active.
class BluffTriviaController
    extends GameController<BluffTriviaState, BluffTriviaMove, BluffTriviaView> {
  BluffTriviaController({required super.setup})
    : super(engine: const BluffTriviaEngine());

  /// Safe to expose: the phase is identical in every player's view, and the
  /// screen needs it to pick a panel.
  BluffTriviaPhase get phase => state.phase;

  int get round => state.round;
  int get totalRounds => state.totalRounds;

  /// Who still needs to write a fake answer, or null when everyone has.
  PlayerId? get nextToSubmit {
    for (final id in state.playerOrder) {
      if (!state.fakeAnswers.containsKey(id)) return id;
    }
    return null;
  }

  /// Who still needs to vote, or null when everyone has.
  PlayerId? get nextToVote {
    for (final id in state.playerOrder) {
      if (!state.votes.containsKey(id)) return id;
    }
    return null;
  }
}
