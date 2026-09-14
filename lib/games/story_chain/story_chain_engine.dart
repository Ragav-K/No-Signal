// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/prompts.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'story_chain_state.dart';

class StoryChainEngine
    implements GameEngine<StoryChainState, StoryChainMove, StoryChainView> {
  const StoryChainEngine();

  @override
  int get minPlayers => 3;

  @override
  int? get maxPlayers => null;

  /// Everyone who contributed. It's a cooperative game — the story is the
  /// prize, and scoring it competitively would push people towards writing
  /// clever lines rather than funny ones.
  static const kContributorPoints = 1;

  /// Laps of the circle. Two gives everyone a second turn once the story has
  /// gone somewhere strange, which is when the good lines happen.
  static const kLapsAroundTheCircle = 2;

  static const kMaxLineLength = 200;

  @override
  StoryChainState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Story chain needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);

    return StoryChainState(
      playerOrder: setup.players.map((p) => p.id).toList(),
      turnIndex: 0,
      starter: kStoryStarters[rng.nextInt(kStoryStarters.length)],
      lines: const [],
      targetLines: setup.playerCount * kLapsAroundTheCircle,
      phase: StoryChainPhase.writing,
    );
  }

  @override
  MoveOutcome<StoryChainState> applyMove(
    StoryChainState state,
    StoryChainMove move,
  ) {
    switch (move) {
      case AddLine(:final text):
        if (state.phase != StoryChainPhase.writing) {
          return const MoveRejected('The story is already finished');
        }

        final trimmed = text.trim();
        if (trimmed.isEmpty) {
          return const MoveRejected('Write something first');
        }
        if (trimmed.length > kMaxLineLength) {
          return const MoveRejected(
            'That is more of a chapter than a sentence',
          );
        }

        final lines = [
          ...state.lines,
          StoryLine(authorId: state.currentWriter, text: trimmed),
        ];

        final next = state.copyWith(
          lines: lines,
          turnIndex: state.turnIndex + 1,
        );

        return MoveAccepted(
          next.isFinished ? next.copyWith(phase: StoryChainPhase.reveal) : next,
        );

      case FinishEarly():
        if (state.phase != StoryChainPhase.writing) {
          return const MoveRejected('The story is already finished');
        }
        if (state.lines.isEmpty) {
          return const MoveRejected('There is no story yet');
        }
        return MoveAccepted(state.copyWith(phase: StoryChainPhase.reveal));
    }
  }

  @override
  StoryChainView viewFor(StoryChainState state, PlayerId viewer) {
    final isReveal = state.phase == StoryChainPhase.reveal;

    return StoryChainView(
      phase: state.phase,
      currentWriter: state.currentWriter,
      youAreWriting: state.currentWriter == viewer,

      // One line. Not the story so far — one line. The full text exists in
      // state from the first sentence onward and is simply never handed out
      // until the reveal.
      previousLine: state.previousLine,

      linesWritten: state.linesWritten,
      linesRemaining: state.linesRemaining,
      targetLines: state.targetLines,
      totalPlayers: state.playerOrder.length,

      starter: isReveal ? state.starter : null,
      fullStory: isReveal ? state.lines : null,
    );
  }

  @override
  bool isComplete(StoryChainState state) =>
      state.phase == StoryChainPhase.reveal;

  @override
  Map<PlayerId, int> roundScores(StoryChainState state) {
    if (!isComplete(state)) return const {};

    final authors = state.lines.map((l) => l.authorId).toSet();
    return {for (final id in authors) id: kContributorPoints};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(StoryChainState state, StoryChainMove move) =>
      switch (move) {
        // The line is unsigned, so the turn order is the signature.
        AddLine() => AuthoredBy(state.currentWriter),
        FinishEarly() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(StoryChainMove move) => switch (move) {
    AddLine(:final text) => {'type': 'addLine', 'text': text},
    FinishEarly() => {'type': 'finishEarly'},
  };

  @override
  StoryChainMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'addLine' => AddLine(json['text']! as String),
        'finishEarly' => const FinishEarly(),
        final unknown => throw ArgumentError(
          'Unknown Story chain move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(StoryChainView view) => {
    'phase': view.phase.name,
    'currentWriter': view.currentWriter,
    'youAreWriting': view.youAreWriting,
    'previousLine': view.previousLine,
    'linesWritten': view.linesWritten,
    'linesRemaining': view.linesRemaining,
    'targetLines': view.targetLines,
    'totalPlayers': view.totalPlayers,
    'starter': view.starter,
    'fullStory': view.fullStory?.map((l) => l.toJson()).toList(),
  };

  @override
  StoryChainView viewFromJson(Map<String, Object?> json) => StoryChainView(
    phase: StoryChainPhase.values.byName(json['phase']! as String),
    currentWriter: json['currentWriter']! as PlayerId,
    youAreWriting: json['youAreWriting']! as bool,
    previousLine: json['previousLine']! as String,
    linesWritten: json['linesWritten']! as int,
    linesRemaining: json['linesRemaining']! as int,
    targetLines: json['targetLines']! as int,
    totalPlayers: json['totalPlayers']! as int,
    starter: json['starter'] as String?,
    fullStory: (json['fullStory'] as List?)
        ?.map((e) => StoryLine.fromJson(e as Map<String, Object?>))
        .toList(),
  );
}
