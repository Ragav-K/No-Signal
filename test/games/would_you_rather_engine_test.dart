import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/would_you_rather_prompts.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/would_you_rather/would_you_rather_engine.dart';
import 'package:no_signal/games/would_you_rather/would_you_rather_state.dart';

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
  group('Would You Rather', () {
    const engine = WouldYouRatherEngine();

    WouldYouRatherState apply(WouldYouRatherState s, WouldYouRatherMove m) =>
        _apply(engine, s, m);

    test('needs at least two players', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        returnsNormally,
      );
    });

    test('rejects more than ten players', () {
      expect(
        () => engine.createInitialState(_setup(players: 11)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 10)),
        returnsNormally,
      );
    });

    test('the deck shuffle is deterministic from the seed', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));
      final c = engine.createInitialState(_setup(seed: 99));

      expect(a.currentPrompt, b.currentPrompt);
      expect(a.deck, b.deck);
      // Different seeds *usually* draw a different opening prompt; if this
      // ever collides by chance, pick a different pair of seeds.
      expect(a.currentPrompt == c.currentPrompt && a.deck == c.deck, isFalse);
    });

    test('opens on round 1, voting phase, with a prompt from the deck', () {
      final s = engine.createInitialState(_setup());

      expect(s.round, 1);
      expect(s.phase, WouldYouRatherPhase.voting);
      expect(kWouldYouRather, contains(s.currentPrompt));
      expect(s.votes, isEmpty);
      expect(s.scores, isEmpty);
    });

    test('recording votes outside the voting phase is rejected', () {
      var s = engine.createInitialState(_setup());
      s = apply(s, const RecordVotes({'p0': true, 'p1': false}));

      expect(
        engine.applyMove(s, const RecordVotes({'p0': true})),
        isA<MoveRejected<WouldYouRatherState>>(),
      );
    });

    test('an unknown voter is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const RecordVotes({'ghost': true})),
        isA<MoveRejected<WouldYouRatherState>>(),
      );
    });

    test('non-voters simply abstain rather than blocking the move', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = apply(s, const RecordVotes({'p0': true}));

      expect(s.votedA, ['p0']);
      expect(s.votedB, isEmpty);
      expect(s.abstained, containsAll(['p1', 'p2', 'p3']));
      expect(s.phase, WouldYouRatherPhase.result);
    });

    test('the split is computed correctly', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = apply(
        s,
        const RecordVotes({'p0': true, 'p1': true, 'p2': false, 'p3': true}),
      );

      expect(s.votedA, containsAll(['p0', 'p1', 'p3']));
      expect(s.votedA.length, 3);
      expect(s.votedB, ['p2']);
    });

    test('majority rules: the larger side scores a point each', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = apply(
        s,
        const RecordVotes({'p0': true, 'p1': true, 'p2': false, 'p3': true}),
      );

      expect(engine.roundScores(s), isEmpty); // game isn't over yet
      expect(s.scoreOf('p0'), WouldYouRatherEngine.kMajorityPoint);
      expect(s.scoreOf('p1'), WouldYouRatherEngine.kMajorityPoint);
      expect(s.scoreOf('p3'), WouldYouRatherEngine.kMajorityPoint);
      expect(s.scoreOf('p2'), 0);
    });

    test('an even split awards nobody', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = apply(
        s,
        const RecordVotes({'p0': true, 'p1': true, 'p2': false, 'p3': false}),
      );

      for (final id in s.playerOrder) {
        expect(s.scoreOf(id), 0);
      }
    });

    test('everyone abstaining is a 0-0 tie and awards nobody', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = apply(s, const RecordVotes({}));

      expect(s.phase, WouldYouRatherPhase.result);
      for (final id in s.playerOrder) {
        expect(s.scoreOf(id), 0);
      }
    });

    test('scores accumulate across rounds', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = apply(s, const RecordVotes({'p0': true, 'p1': true, 'p2': false}));
      s = apply(s, const NextPrompt());
      s = apply(s, const RecordVotes({'p0': true, 'p1': true, 'p2': false}));

      expect(s.scoreOf('p0'), 2 * WouldYouRatherEngine.kMajorityPoint);
      expect(s.scoreOf('p1'), 2 * WouldYouRatherEngine.kMajorityPoint);
      expect(s.scoreOf('p2'), 0);
    });

    test('next prompt advances the round and clears votes', () {
      var s = engine.createInitialState(_setup());
      final firstPrompt = s.currentPrompt;
      s = apply(s, const RecordVotes({'p0': true}));
      s = apply(s, const NextPrompt());

      expect(s.round, 2);
      expect(s.currentPrompt, isNot(firstPrompt));
      expect(s.votes, isEmpty);
      expect(s.phase, WouldYouRatherPhase.voting);
    });

    test('next prompt before a reveal is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const NextPrompt()),
        isA<MoveRejected<WouldYouRatherState>>(),
      );
    });

    test('skipping moves on without counting anything', () {
      var s = engine.createInitialState(_setup());
      final firstPrompt = s.currentPrompt;

      s = apply(s, const SkipPrompt());

      expect(s.currentPrompt, isNot(firstPrompt));
      expect(s.votes, isEmpty);
      expect(s.scores, isEmpty);
      expect(s.phase, WouldYouRatherPhase.voting);
    });

    test('skipping during the result phase is rejected', () {
      var s = engine.createInitialState(_setup());
      s = apply(s, const RecordVotes({'p0': true}));

      expect(
        engine.applyMove(s, const SkipPrompt()),
        isA<MoveRejected<WouldYouRatherState>>(),
      );
    });

    test('the game ends at the round limit', () {
      var s = engine.createInitialState(_setup(players: 3));

      for (var round = 1; round <= WouldYouRatherEngine.kRoundLimit; round++) {
        expect(s.phase, WouldYouRatherPhase.voting);
        s = apply(s, const RecordVotes({'p0': true, 'p1': false}));
        s = apply(s, const NextPrompt());
      }

      expect(s.phase, WouldYouRatherPhase.gameOver);
      expect(engine.isComplete(s), isTrue);
    });

    test('the game ends early if the deck runs out first', () {
      // The real deck (44 prompts) outlasts the round limit (10), so every
      // *real* game ends on the round limit — this constructs a state with
      // an artificially short deck directly to exercise the "deck ran dry"
      // branch of "whichever comes first" in isolation.
      var s = WouldYouRatherState(
        playerOrder: const ['p0', 'p1'],
        deck: const [(optionA: 'A2', optionB: 'B2')],
        currentPrompt: (optionA: 'A1', optionB: 'B1'),
        votes: const {},
        round: 1,
        roundLimit: WouldYouRatherEngine.kRoundLimit,
        scores: const {},
        phase: WouldYouRatherPhase.voting,
      );

      s = apply(s, const SkipPrompt()); // consumes the last deck prompt
      expect(s.deck, isEmpty);
      expect(s.phase, WouldYouRatherPhase.voting);
      expect(s.round, lessThan(WouldYouRatherEngine.kRoundLimit));

      s = apply(s, const SkipPrompt()); // deck is now empty -> game over

      expect(s.phase, WouldYouRatherPhase.gameOver);
      expect(s.round, lessThan(WouldYouRatherEngine.kRoundLimit));
    });

    test('roundScores mirrors the running scores only once the game is over', () {
      var s = engine.createInitialState(_setup(players: 3));
      expect(engine.roundScores(s), isEmpty);

      for (var round = 1; round <= WouldYouRatherEngine.kRoundLimit; round++) {
        s = apply(s, const RecordVotes({'p0': true, 'p1': true, 'p2': false}));
        s = apply(s, const NextPrompt());
      }

      expect(engine.isComplete(s), isTrue);
      expect(engine.roundScores(s), {
        'p0': WouldYouRatherEngine.kRoundLimit * WouldYouRatherEngine.kMajorityPoint,
        'p1': WouldYouRatherEngine.kRoundLimit * WouldYouRatherEngine.kMajorityPoint,
      });
    });

    test('EndGame ends the game immediately and rejects on a second call', () {
      var s = engine.createInitialState(_setup());
      s = apply(s, const EndGame());

      expect(s.phase, WouldYouRatherPhase.gameOver);
      expect(
        engine.applyMove(s, const EndGame()),
        isA<MoveRejected<WouldYouRatherState>>(),
      );
    });

    test('moves survive a JSON round trip', () {
      for (final m in <WouldYouRatherMove>[
        const RecordVotes({'p0': true, 'p1': false}),
        const RecordVotes({}),
        const NextPrompt(),
        const SkipPrompt(),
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

    test('views survive a JSON round trip', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = apply(s, const RecordVotes({'p0': true, 'p1': true, 'p2': false}));

      final view = engine.viewFor(s, 'p0');
      final json = engine.viewToJson(view);
      final restored = engine.viewFromJson(json);

      expect(engine.viewToJson(restored), json);
    });
  });
}
