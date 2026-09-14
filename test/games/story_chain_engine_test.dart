import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/prompts.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/story_chain/story_chain_engine.dart';
import 'package:no_signal/games/story_chain/story_chain_state.dart';

// One game per test file, deliberately.
//
// Truth or Dare and Never Have I Ever both define a move called `EndGame`.
// That is fine in the app — each lives in its own library and nothing imports
// two games at once — but a combined test file has to import both and the
// names collide. Splitting per game keeps the move names short and readable
// inside each engine, which is where they are actually read.

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

/// Applies a move, failing loudly if the engine rejected it.
S _apply<S extends Object, M extends Object, V extends Object>(
  GameEngine<S, M, V> engine,
  S state,
  M move,
) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

void main() {
  // ====================================================== Story chain
  group('Story chain', () {
    const engine = StoryChainEngine();

    StoryChainState apply(StoryChainState s, StoryChainMove m) =>
        _apply(engine, s, m);

    test('needs three players', () {
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        throwsArgumentError,
      );
    });

    test('everyone gets the same number of turns', () {
      final s = engine.createInitialState(_setup(players: 5));
      expect(
        s.targetLines,
        5 * StoryChainEngine.kLapsAroundTheCircle,
        reason: 'the story should not end mid-lap',
      );
    });

    test('opens on a starter from the bank', () {
      final s = engine.createInitialState(_setup());
      expect(kStoryStarters, contains(s.starter));
      expect(s.previousLine, s.starter);
    });

    test('a writer sees ONLY the previous line, never the story so far', () {
      var s = engine.createInitialState(_setup(players: 3));

      s = apply(s, const AddLine('The dog had opinions about this.'));
      s = apply(s, const AddLine('Nobody had asked the dog.'));

      final view = engine.viewFor(s, s.currentWriter);

      expect(view.previousLine, 'Nobody had asked the dog.');
      expect(view.fullStory, isNull, reason: 'the story is not handed out yet');
      expect(view.starter, isNull);
    });

    test('the first writer sees the starter as their previous line', () {
      final s = engine.createInitialState(_setup());
      expect(engine.viewFor(s, s.currentWriter).previousLine, s.starter);
    });

    test('turn passes after each line', () {
      var s = engine.createInitialState(_setup(players: 3));
      final first = s.currentWriter;

      s = apply(s, const AddLine('Something happened.'));

      expect(s.currentWriter, isNot(first));
      expect(s.lines.single.authorId, first);
    });

    test('lines are trimmed, and blanks refused', () {
      var s = engine.createInitialState(_setup());

      expect(
        engine.applyMove(s, const AddLine('   ')),
        isA<MoveRejected<StoryChainState>>(),
      );

      s = apply(s, const AddLine('   Padded.   '));
      expect(s.lines.single.text, 'Padded.');
    });

    test('an essay is refused', () {
      final s = engine.createInitialState(_setup());
      final essay = 'a' * (StoryChainEngine.kMaxLineLength + 1);

      expect(
        engine.applyMove(s, AddLine(essay)),
        isA<MoveRejected<StoryChainState>>(),
      );
    });

    test('reaching the target reveals the story', () {
      var s = engine.createInitialState(_setup(players: 3));

      for (var i = 0; i < s.targetLines; i++) {
        expect(s.phase, StoryChainPhase.writing);
        s = apply(s, AddLine('Line $i.'));
      }

      expect(s.phase, StoryChainPhase.reveal);
      expect(engine.isComplete(s), isTrue);

      final view = engine.viewFor(s, 'p0');
      expect(view.fullStory, hasLength(s.targetLines));
      expect(view.starter, s.starter);
    });

    test('everyone sees the same full story at the reveal', () {
      var s = engine.createInitialState(_setup(players: 3));
      for (var i = 0; i < s.targetLines; i++) {
        s = apply(s, AddLine('Line $i.'));
      }

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.fullStory!.map((l) => l.text).toList(), [
          for (var i = 0; i < s.targetLines; i++) 'Line $i.',
        ]);
      }
    });

    test('can finish early, but not before anything is written', () {
      final fresh = engine.createInitialState(_setup());
      expect(
        engine.applyMove(fresh, const FinishEarly()),
        isA<MoveRejected<StoryChainState>>(),
      );

      var s = apply(fresh, const AddLine('And then it ended.'));
      s = apply(s, const FinishEarly());
      expect(s.phase, StoryChainPhase.reveal);
    });

    test('nothing can be added after the reveal', () {
      var s = engine.createInitialState(_setup());
      s = apply(s, const AddLine('One line.'));
      s = apply(s, const FinishEarly());

      expect(
        engine.applyMove(s, const AddLine('Sneaky.')),
        isA<MoveRejected<StoryChainState>>(),
      );
    });

    test('every contributor scores — it is cooperative', () {
      var s = engine.createInitialState(_setup(players: 3));
      for (var i = 0; i < s.targetLines; i++) {
        s = apply(s, AddLine('Line $i.'));
      }

      expect(engine.roundScores(s), {
        'p0': StoryChainEngine.kContributorPoints,
        'p1': StoryChainEngine.kContributorPoints,
        'p2': StoryChainEngine.kContributorPoints,
      });
    });

    test('someone who never wrote does not score', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = apply(s, const AddLine('Only p0 wrote.'));
      s = apply(s, const FinishEarly());

      expect(engine.roundScores(s).keys, ['p0']);
    });

    test('views round-trip, keeping the story hidden mid-game', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = apply(s, const AddLine('A line.'));

      final view = engine.viewFor(s, s.currentWriter);
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.previousLine, 'A line.');
      expect(back.fullStory, isNull);
      expect(back.youAreWriting, isTrue);
    });

    test('the reveal view round-trips with the whole story', () {
      var s = engine.createInitialState(_setup(players: 3));
      for (var i = 0; i < s.targetLines; i++) {
        s = apply(s, AddLine('Line $i.'));
      }

      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.fullStory!.length, view.fullStory!.length);
      expect(back.fullStory!.first.text, view.fullStory!.first.text);
      expect(back.fullStory!.first.authorId, view.fullStory!.first.authorId);
      expect(back.starter, view.starter);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <StoryChainMove>[
        const AddLine('Hello.'),
        const FinishEarly(),
      ]) {
        expect(
          engine.moveToJson(engine.moveFromJson(engine.moveToJson(m))),
          engine.moveToJson(m),
        );
      }
      expect(
        () => engine.moveFromJson({'type': 'nonsense'}),
        throwsArgumentError,
      );
    });
  });
}
