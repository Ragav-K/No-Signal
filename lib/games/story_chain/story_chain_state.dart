// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum StoryChainPhase {
  /// The phone is with one player, who sees only the previous sentence.
  writing,

  /// The whole story, read aloud.
  reveal,
}

/// One contribution.
class StoryLine {
  final PlayerId authorId;
  final String text;

  const StoryLine({required this.authorId, required this.text});

  Map<String, Object?> toJson() => {'authorId': authorId, 'text': text};

  factory StoryLine.fromJson(Map<String, Object?> json) => StoryLine(
    authorId: json['authorId']! as PlayerId,
    text: json['text']! as String,
  );
}

/// The complete truth about a story.
///
/// The only cooperative-ish game in this tranche, and the one where rule #3
/// does the most visible work: the full story exists in state from the first
/// sentence, and the engine hands each writer exactly one line of it.
class StoryChainState {
  final List<PlayerId> playerOrder;
  final int turnIndex;

  /// The opening line, drawn from the bank. Shown to the first writer as their
  /// "previous sentence".
  final String starter;

  final List<StoryLine> lines;

  /// How many sentences the story runs for. Everyone gets the same number of
  /// turns, so the story can't end on an awkward half-lap of the circle.
  final int targetLines;

  final StoryChainPhase phase;

  const StoryChainState({
    required this.playerOrder,
    required this.turnIndex,
    required this.starter,
    required this.lines,
    required this.targetLines,
    required this.phase,
  });

  StoryChainState copyWith({
    int? turnIndex,
    List<StoryLine>? lines,
    StoryChainPhase? phase,
  }) => StoryChainState(
    playerOrder: playerOrder,
    turnIndex: turnIndex ?? this.turnIndex,
    starter: starter,
    lines: lines ?? this.lines,
    targetLines: targetLines,
    phase: phase ?? this.phase,
  );

  PlayerId get currentWriter => playerOrder[turnIndex % playerOrder.length];

  /// The one line the current writer is allowed to see.
  ///
  /// This is the whole game. Seeing the full story would let each writer steer
  /// toward a coherent ending, and coherence is precisely what makes it dull —
  /// the comedy comes from six people confidently building different stories.
  String get previousLine => lines.isEmpty ? starter : lines.last.text;

  int get linesWritten => lines.length;

  int get linesRemaining => targetLines - lines.length;

  bool get isFinished => lines.length >= targetLines;
}

sealed class StoryChainMove {
  const StoryChainMove();
}

final class AddLine extends StoryChainMove {
  final String text;
  const AddLine(this.text);
}

/// Wrap it up early — a story that has found its ending shouldn't be forced to
/// limp to the target.
final class FinishEarly extends StoryChainMove {
  const FinishEarly();
}

class StoryChainView {
  final StoryChainPhase phase;
  final PlayerId currentWriter;
  final bool youAreWriting;

  /// Only ever one line, until the reveal.
  final String previousLine;

  final int linesWritten;
  final int linesRemaining;
  final int targetLines;
  final int totalPlayers;

  // --- Only populated once phase == reveal ---
  final String? starter;
  final List<StoryLine>? fullStory;

  const StoryChainView({
    required this.phase,
    required this.currentWriter,
    required this.youAreWriting,
    required this.previousLine,
    required this.linesWritten,
    required this.linesRemaining,
    required this.targetLines,
    required this.totalPlayers,
    this.starter,
    this.fullStory,
  });
}
