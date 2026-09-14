import '../../core/player.dart';
import '../../shell/game_controller.dart';
import 'story_chain_engine.dart';
import 'story_chain_state.dart';

class StoryChainController
    extends GameController<StoryChainState, StoryChainMove, StoryChainView> {
  StoryChainController({required super.setup})
    : super(engine: const StoryChainEngine());

  /// Mirrors the engine's limit so the text field can show a counter without
  /// the screen importing the engine. The engine remains the real validator.
  static const maxLineLength = StoryChainEngine.kMaxLineLength;

  StoryChainPhase get phase => state.phase;

  PlayerId get currentWriter => state.currentWriter;
}
