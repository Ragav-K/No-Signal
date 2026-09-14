import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/prompts.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/never_have_i_ever/never_have_i_ever_engine.dart';
import 'package:no_signal/games/never_have_i_ever/never_have_i_ever_state.dart';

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
  // ================================================ Never Have I Ever
  group('Never Have I Ever', () {
    const engine = NeverHaveIEverEngine();

    NeverHaveIEverState apply(NeverHaveIEverState s, NeverHaveIEverMove m) =>
        _apply(engine, s, m);

    test('needs three players', () {
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 3)),
        returnsNormally,
      );
    });

    test(
      'opens with a statement from the deck and everyone on ten fingers',
      () {
        final s = engine.createInitialState(_setup());

        expect(kNeverHaveIEver, contains(s.currentStatement));
        for (final id in s.playerOrder) {
          expect(s.fingersLeft(id), NeverHaveIEverState.kFingerLimit);
          expect(s.isOut(id), isFalse);
        }
      },
    );

    test('confessing puts a finger down and draws the next statement', () {
      var s = engine.createInitialState(_setup());
      final first = s.currentStatement;

      s = apply(s, const RecordConfessions({'p0', 'p2'}));

      expect(s.confessionsBy('p0'), 1);
      expect(s.confessionsBy('p2'), 1);
      expect(s.confessionsBy('p1'), 0);
      expect(s.currentStatement, isNot(first));
    });

    test('nobody confessing is still a valid answer', () {
      var s = engine.createInitialState(_setup());
      s = apply(s, const RecordConfessions({}));

      for (final id in s.playerOrder) {
        expect(s.confessionsBy(id), 0);
      }
      expect(s.phase, NeverHaveIEverPhase.statement);
    });

    test('an unknown confessor is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const RecordConfessions({'ghost'})),
        isA<MoveRejected<NeverHaveIEverState>>(),
      );
    });

    test('skipping moves on without counting anything', () {
      var s = engine.createInitialState(_setup());
      final first = s.currentStatement;

      s = apply(s, const SkipStatement());

      expect(s.currentStatement, isNot(first));
      expect(s.confessions, isEmpty);
    });

    test('running out of fingers ends the game', () {
      var s = engine.createInitialState(_setup(players: 3));

      for (var i = 0; i < NeverHaveIEverState.kFingerLimit; i++) {
        expect(s.phase, NeverHaveIEverPhase.statement);
        s = apply(s, const RecordConfessions({'p0'}));
      }

      expect(s.isOut('p0'), isTrue);
      expect(s.eliminated, ['p0']);
      expect(s.phase, NeverHaveIEverPhase.result);
      expect(engine.isComplete(s), isTrue);
    });

    test('one statement can knock out two people at once', () {
      var s = engine.createInitialState(_setup(players: 3));

      for (var i = 0; i < NeverHaveIEverState.kFingerLimit - 1; i++) {
        s = apply(s, const RecordConfessions({'p0', 'p1'}));
      }
      s = apply(s, const RecordConfessions({'p0', 'p1'}));

      expect(s.eliminated, containsAll(['p0', 'p1']));
      expect(s.phase, NeverHaveIEverPhase.result);
    });

    test('the cleanest player scores, and ties all score', () {
      var s = engine.createInitialState(_setup(players: 3));

      for (var i = 0; i < NeverHaveIEverState.kFingerLimit; i++) {
        s = apply(s, const RecordConfessions({'p0'}));
      }

      // p1 and p2 never confessed, so they tie on zero.
      expect(engine.roundScores(s), {
        'p1': NeverHaveIEverEngine.kCleanestWin,
        'p2': NeverHaveIEverEngine.kCleanestWin,
      });
    });

    test('no score before the game ends', () {
      final s = engine.createInitialState(_setup());
      expect(engine.roundScores(s), isEmpty);
    });

    test('the deck wraps rather than running dry', () {
      var s = engine.createInitialState(_setup());
      for (var i = 0; i < kNeverHaveIEver.length + 5; i++) {
        s = apply(s, const SkipStatement());
        expect(s.currentStatement, isNotEmpty);
      }
    });

    test('moves survive a JSON round trip', () {
      for (final m in <NeverHaveIEverMove>[
        const RecordConfessions({'p0', 'p1'}),
        const RecordConfessions({}),
        const SkipStatement(),
        const EndGame(),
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
