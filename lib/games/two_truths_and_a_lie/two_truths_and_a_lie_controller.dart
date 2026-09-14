import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'two_truths_and_a_lie_engine.dart';
import 'two_truths_and_a_lie_state.dart';

/// Two Truths and a Lie's controller.
///
/// Everything generic — the single [submit] path, the filtered [viewFor],
/// the deliberate absence of a raw-state getter — lives in [GameController].
/// What's left here is only what's specific to this game: whose turn it is
/// to author, and which phase is active.
class TwoTruthsAndALieController
    extends
        GameController<
          TwoTruthsAndALieState,
          TwoTruthsMove,
          TwoTruthsAndALieView
        > {
  TwoTruthsAndALieController({required super.setup})
    : super(engine: const TwoTruthsAndALieEngine());

  /// Safe to expose: the phase is identical in every player's view, and the
  /// screen needs it to pick a panel.
  TwoTruthsPhase get phase => state.phase;

  /// Whoever is authoring (or just authored) this turn.
  PlayerId get authorId => state.authorId;

  /// Everyone except the author, in roster order — who still needs to vote.
  List<PlayerId> get voters => state.voters;

  /// Who among [voters] still hasn't voted, or null once everyone has.
  PlayerId? get nextToVote {
    for (final id in state.voters) {
      if (!state.votes.containsKey(id)) return id;
    }
    return null;
  }
}
