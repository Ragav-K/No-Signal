import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/most_likely_to_prompts.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/most_likely_to/most_likely_to_engine.dart';
import 'package:no_signal/games/most_likely_to/most_likely_to_state.dart';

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
  group('Most Likely To', () {
    const engine = MostLikelyToEngine();

    MostLikelyToState apply(MostLikelyToState s, MostLikelyToMove m) =>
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

    test('caps at ten players', () {
      expect(engine.maxPlayers, 10);
    });

    test('opens with a prompt from the deck, round 1, and empty scores', () {
      final s = engine.createInitialState(_setup());

      expect(kMostLikelyToPrompts, contains(s.currentPrompt));
      expect(s.roundNumber, 1);
      expect(s.roundLimit, MostLikelyToState.kRoundLimit);
      expect(s.scores, isEmpty);
      expect(s.phase, MostLikelyToPhase.voting);
    });

    test('the shuffle is deterministic for a given seed', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));
      final c = engine.createInitialState(_setup(seed: 99));

      expect(a.currentPrompt, b.currentPrompt);
      expect(a.deck, b.deck);
      // Not a hard guarantee (two seeds *could* coincide), but astronomically
      // unlikely across a 45+ entry deck, and a good canary for a broken
      // shuffle that always returns the same order.
      expect(a.deck, isNot(c.deck));
    });

    test('a self-vote is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const RecordVotes({'p0': 'p0', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'})),
        isA<MoveRejected<MostLikelyToState>>(),
      );
    });

    test('a vote for a non-existent player is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(
          s,
          const RecordVotes({'p0': 'ghost', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'}),
        ),
        isA<MoveRejected<MostLikelyToState>>(),
      );
    });

    test('a vote from a non-existent player is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(
          s,
          const RecordVotes({
            'ghost': 'p0',
            'p1': 'p0',
            'p2': 'p0',
            'p3': 'p0',
          }),
        ),
        isA<MoveRejected<MostLikelyToState>>(),
      );
    });

    test('an incomplete ballot is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const RecordVotes({'p0': 'p1', 'p1': 'p0'})),
        isA<MoveRejected<MostLikelyToState>>(),
      );
    });

    test('voting when there is no prompt on the table is rejected', () {
      var s = engine.createInitialState(_setup());
      s = apply(
        s,
        const RecordVotes({'p0': 'p1', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'}),
      );
      expect(s.phase, MostLikelyToPhase.roundResult);
      expect(
        engine.applyMove(
          s,
          const RecordVotes({'p0': 'p1', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'}),
        ),
        isA<MoveRejected<MostLikelyToState>>(),
      );
    });

    test('votes are tallied and the plurality wins the round', () {
      var s = engine.createInitialState(_setup());
      s = apply(
        s,
        const RecordVotes({'p0': 'p1', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'}),
      );

      expect(s.phase, MostLikelyToPhase.roundResult);
      expect(s.lastVoteCounts, {'p1': 1, 'p0': 3});
      expect(s.lastWinners, ['p0']);
      expect(s.scores, {'p0': MostLikelyToEngine.kRoundWin});
    });

    test('a tie for the most votes splits the point — everyone tied scores', () {
      var s = engine.createInitialState(_setup());
      // p0 and p1 both get 2 votes; nobody else gets any.
      s = apply(
        s,
        const RecordVotes({'p0': 'p1', 'p1': 'p0', 'p2': 'p0', 'p3': 'p1'}),
      );

      expect(s.lastVoteCounts, {'p1': 2, 'p0': 2});
      expect(s.lastWinners, containsAll(['p0', 'p1']));
      expect(s.lastWinners!.length, 2);
      expect(s.scores, {
        'p0': MostLikelyToEngine.kRoundWin,
        'p1': MostLikelyToEngine.kRoundWin,
      });
    });

    test('scores accumulate across rounds', () {
      var s = engine.createInitialState(_setup());
      s = apply(
        s,
        const RecordVotes({'p0': 'p1', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'}),
      );
      s = apply(s, const NextPrompt());
      expect(s.phase, MostLikelyToPhase.voting);
      expect(s.roundNumber, 2);

      s = apply(
        s,
        const RecordVotes({'p0': 'p1', 'p1': 'p2', 'p2': 'p1', 'p3': 'p1'}),
      );

      expect(s.scores['p0'], MostLikelyToEngine.kRoundWin);
      expect(s.scores['p1'], MostLikelyToEngine.kRoundWin);
    });

    test('NextPrompt is rejected outside the result phase', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const NextPrompt()),
        isA<MoveRejected<MostLikelyToState>>(),
      );
    });

    test('skipping a prompt advances the round without scoring anyone', () {
      var s = engine.createInitialState(_setup());
      final first = s.currentPrompt;

      s = apply(s, const SkipPrompt());

      expect(s.currentPrompt, isNot(first));
      expect(s.roundNumber, 2);
      expect(s.phase, MostLikelyToPhase.voting);
      expect(s.scores, isEmpty);
    });

    test('the game ends after the round limit', () {
      var s = engine.createInitialState(_setup());
      for (var round = 1; round <= MostLikelyToState.kRoundLimit; round++) {
        expect(s.phase, MostLikelyToPhase.voting);
        s = apply(
          s,
          const RecordVotes({'p0': 'p1', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'}),
        );
        expect(s.phase, MostLikelyToPhase.roundResult);
        if (round < MostLikelyToState.kRoundLimit) {
          s = apply(s, const NextPrompt());
        }
      }

      s = apply(s, const NextPrompt());
      expect(s.phase, MostLikelyToPhase.gameOver);
      expect(engine.isComplete(s), isTrue);
    });

    test('the game ends when the deck runs out, even under the round limit', () {
      // Hand-build a state with a short deck and a round limit far beyond
      // it — the deck should end the match first via SkipPrompt, which
      // doesn't reshuffle (unlike Never Have I Ever, a match-length game
      // shouldn't quietly become endless).
      var s = const MostLikelyToState(
        playerOrder: ['p0', 'p1', 'p2', 'p3'],
        deck: ['one more prompt'],
        currentPrompt: 'first prompt',
        roundNumber: 1,
        roundLimit: 1000,
        scores: {},
        phase: MostLikelyToPhase.voting,
      );

      s = apply(s, const SkipPrompt()); // draws the last deck entry
      expect(s.phase, MostLikelyToPhase.voting);
      expect(s.deck, isEmpty);

      s = apply(s, const SkipPrompt()); // deck is now empty
      expect(s.phase, MostLikelyToPhase.gameOver);
    });

    test('EndGame ends the match early and freezes the scores', () {
      var s = engine.createInitialState(_setup());
      s = apply(
        s,
        const RecordVotes({'p0': 'p1', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'}),
      );
      final scoresBeforeEnd = s.scores;

      s = apply(s, const EndGame());

      expect(s.phase, MostLikelyToPhase.gameOver);
      expect(s.scores, scoresBeforeEnd);
      expect(
        engine.applyMove(s, const EndGame()),
        isA<MoveRejected<MostLikelyToState>>(),
      );
    });

    test('roundScores is empty until the game is complete, then final', () {
      var s = engine.createInitialState(_setup());
      expect(engine.roundScores(s), isEmpty);

      s = apply(
        s,
        const RecordVotes({'p0': 'p1', 'p1': 'p0', 'p2': 'p0', 'p3': 'p0'}),
      );
      expect(engine.roundScores(s), isEmpty); // roundResult isn't complete

      s = apply(s, const EndGame());
      expect(engine.roundScores(s), {'p0': MostLikelyToEngine.kRoundWin});
    });

    test('moves survive a JSON round trip', () {
      for (final m in <MostLikelyToMove>[
        const RecordVotes({'p0': 'p1', 'p1': 'p0'}),
        const SkipPrompt(),
        const NextPrompt(),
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
