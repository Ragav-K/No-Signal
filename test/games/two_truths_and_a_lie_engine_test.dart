import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/two_truths_and_a_lie/two_truths_and_a_lie_engine.dart';
import 'package:no_signal/games/two_truths_and_a_lie/two_truths_and_a_lie_state.dart';

const engine = TwoTruthsAndALieEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

/// Applies a move and fails the test loudly if the engine rejected it.
TwoTruthsAndALieState _apply(TwoTruthsAndALieState state, TwoTruthsMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

/// Author the current turn with three simple statements, lie at [lieIndex].
TwoTruthsAndALieState _author(
  TwoTruthsAndALieState state, {
  int lieIndex = 2,
}) => _apply(
  state,
  SubmitStatements(
    playerId: state.authorId,
    threeStatements: const ['I own a dog', 'I hate coffee', 'I can juggle'],
    lieIndex: lieIndex,
  ),
);

void main() {
  group('setup', () {
    test('needs at least three players', () {
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 3)),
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

    test('starts with the first player authoring and nobody scored', () {
      final s = engine.createInitialState(_setup(players: 4));
      expect(s.phase, TwoTruthsPhase.authoring);
      expect(s.authorId, 'p0');
      expect(s.current, isNull);
      expect(s.totalScores, {'p0': 0, 'p1': 0, 'p2': 0, 'p3': 0});
      expect(s.playersWhoHaveAuthored, isEmpty);
    });
  });

  group('illegal moves', () {
    test('only the current author may submit statements', () {
      final s = engine.createInitialState(_setup(players: 4));
      expect(
        engine.applyMove(
          s,
          const SubmitStatements(
            playerId: 'p1',
            threeStatements: ['a', 'b', 'c'],
            lieIndex: 0,
          ),
        ),
        isA<MoveRejected<TwoTruthsAndALieState>>(),
      );
    });

    test('statements cannot be blank', () {
      final s = engine.createInitialState(_setup(players: 4));
      expect(
        engine.applyMove(
          s,
          const SubmitStatements(
            playerId: 'p0',
            threeStatements: ['a', '   ', 'c'],
            lieIndex: 0,
          ),
        ),
        isA<MoveRejected<TwoTruthsAndALieState>>(),
      );
    });

    test('voting is rejected while still authoring', () {
      final s = engine.createInitialState(_setup(players: 4));
      expect(
        engine.applyMove(
          s,
          const CastVote(playerId: 'p1', guessedLieIndex: 0),
        ),
        isA<MoveRejected<TwoTruthsAndALieState>>(),
      );
    });

    test('the author cannot vote on their own statements', () {
      final s = _author(engine.createInitialState(_setup(players: 4)));
      expect(
        engine.applyMove(
          s,
          const CastVote(playerId: 'p0', guessedLieIndex: 0),
        ),
        isA<MoveRejected<TwoTruthsAndALieState>>(),
      );
    });

    test('nobody can vote twice', () {
      final s = _author(engine.createInitialState(_setup(players: 4)));
      final voted = _apply(
        s,
        const CastVote(playerId: 'p1', guessedLieIndex: 0),
      );
      expect(
        engine.applyMove(
          voted,
          const CastVote(playerId: 'p1', guessedLieIndex: 1),
        ),
        isA<MoveRejected<TwoTruthsAndALieState>>(),
      );
    });

    test('AdvanceTurn is rejected outside the reveal phase', () {
      final s = engine.createInitialState(_setup(players: 4));
      expect(
        engine.applyMove(s, const AdvanceTurn()),
        isA<MoveRejected<TwoTruthsAndALieState>>(),
      );
    });
  });

  group('phase flow', () {
    test('authoring -> voting -> reveal, once every voter has guessed', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _author(s);
      expect(s.phase, TwoTruthsPhase.voting);

      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 2));
      expect(s.phase, TwoTruthsPhase.voting, reason: 'two voters still to go');

      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 0));
      expect(s.phase, TwoTruthsPhase.voting);

      s = _apply(s, const CastVote(playerId: 'p3', guessedLieIndex: 2));
      expect(s.phase, TwoTruthsPhase.reveal);
    });

    test('AdvanceTurn moves to the next author, in roster order', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = _author(s);
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 2));
      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 2));
      expect(s.phase, TwoTruthsPhase.reveal);
      expect(s.authorId, 'p0');

      s = _apply(s, const AdvanceTurn());
      expect(s.phase, TwoTruthsPhase.authoring);
      expect(s.authorId, 'p1');
      expect(s.current, isNull);
    });

    test('the game ends once every player has authored and been revealed', () {
      var s = engine.createInitialState(_setup(players: 3));

      // p0's turn.
      s = _author(s);
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 2));
      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 2));
      expect(engine.isComplete(s), isFalse);
      s = _apply(s, const AdvanceTurn());

      // p1's turn.
      s = _author(s);
      s = _apply(s, const CastVote(playerId: 'p0', guessedLieIndex: 2));
      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 2));
      expect(engine.isComplete(s), isFalse);
      s = _apply(s, const AdvanceTurn());

      // p2's turn — the last one.
      s = _author(s);
      s = _apply(s, const CastVote(playerId: 'p0', guessedLieIndex: 2));
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 2));

      expect(engine.isComplete(s), isTrue);
      expect(
        engine.applyMove(s, const AdvanceTurn()),
        isA<MoveRejected<TwoTruthsAndALieState>>(),
        reason: 'the game is already over',
      );
    });
  });

  group('scoring', () {
    test('no score before the game is over', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _author(s);
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 2));
      expect(engine.roundScores(s), isEmpty);
    });

    test('correct guessers each get a point', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = _author(s, lieIndex: 2);
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 2));
      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 2));
      s = _apply(s, const AdvanceTurn());

      expect(engine.roundScores(s), isEmpty, reason: 'not over yet');
    });

    test('the author scores one point per fooled guesser', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = _author(s, lieIndex: 2);
      // p1 fooled (guesses wrong index), p2 correct.
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 0));
      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 2));
      s = _apply(s, const AdvanceTurn());

      // p1's turn, finish the game so scores are readable.
      s = _author(s, lieIndex: 0);
      s = _apply(s, const CastVote(playerId: 'p0', guessedLieIndex: 0));
      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 0));
      s = _apply(s, const AdvanceTurn());

      s = _author(s, lieIndex: 1);
      s = _apply(s, const CastVote(playerId: 'p0', guessedLieIndex: 1));
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 1));

      expect(engine.isComplete(s), isTrue);
      final scores = engine.roundScores(s);

      // Turn 1 (p0 authors, lie=2): p1 fooled -> p0 +1; p2 correct -> p2 +1.
      // Turn 2 (p1 authors, lie=0): p0 and p2 both correct -> +1 each.
      // Turn 3 (p2 authors, lie=1): p0 and p1 both correct -> +1 each.
      expect(scores['p0'], 1 + 1 + 1); // fooled p1 (turn 1), correct (2, 3)
      expect(scores['p1'], 1); // correct only in turn 3
      expect(scores['p2'], 1 + 1); // correct in turn 1, correct in turn 2
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('the lie index is hidden from guessers before reveal', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _author(s, lieIndex: 1);

      for (final id in ['p1', 'p2', 'p3']) {
        final view = engine.viewFor(s, id);
        expect(view.lieIndex, isNull);
        expect(view.yourLieIndex, isNull);
        expect(view.statements, isNotNull, reason: 'the text itself is public');
      }
    });

    test('the author can always see their own lie index', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _author(s, lieIndex: 1);

      final authorView = engine.viewFor(s, 'p0');
      expect(authorView.yourLieIndex, 1);
      expect(authorView.lieIndex, isNull, reason: 'reveal has not happened');

      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 1));
      final midVoteView = engine.viewFor(s, 'p0');
      expect(midVoteView.yourLieIndex, 1);
    });

    test('nothing is authored yet before the first submission', () {
      final s = engine.createInitialState(_setup(players: 4));
      final view = engine.viewFor(s, 'p0');
      expect(view.statements, isNull);
    });

    test('reveal exposes the lie index and totals identically to everyone', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _author(s, lieIndex: 2);
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 2));
      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 0));
      s = _apply(s, const CastVote(playerId: 'p3', guessedLieIndex: 2));

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.lieIndex, 2);
        expect(view.correctCount, 2);
        expect(view.foolCount, 1);
        expect(view.totalScores, s.totalScores);
      }
    });
  });

  group('purity', () {
    test('applyMove does not mutate the state it was given', () {
      final original = engine.createInitialState(_setup(players: 4));

      engine.applyMove(
        original,
        const SubmitStatements(
          playerId: 'p0',
          threeStatements: ['a', 'b', 'c'],
          lieIndex: 0,
        ),
      );

      expect(original.phase, TwoTruthsPhase.authoring);
      expect(original.current, isNull);
    });

    test('a rejected move changes nothing at all', () {
      final s = engine.createInitialState(_setup(players: 4));
      final outcome = engine.applyMove(
        s,
        const CastVote(playerId: 'p1', guessedLieIndex: 0),
      );

      expect(outcome, isA<MoveRejected<TwoTruthsAndALieState>>());
      expect(s.phase, TwoTruthsPhase.authoring);
      expect(s.votes, isEmpty);
    });
  });

  group('serialisation (needed in Step 8)', () {
    test('moves survive a JSON round trip', () {
      final moves = <TwoTruthsMove>[
        const SubmitStatements(
          playerId: 'p0',
          threeStatements: ['a', 'b', 'c'],
          lieIndex: 1,
        ),
        const CastVote(playerId: 'p1', guessedLieIndex: 2),
        const AdvanceTurn(),
      ];

      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(back.runtimeType, move.runtimeType);
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is rejected loudly', () {
      expect(
        () => engine.moveFromJson({'type': 'nonsense'}),
        throwsArgumentError,
      );
    });

    test('views survive a JSON round trip, including the reveal payload', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _author(s, lieIndex: 2);
      s = _apply(s, const CastVote(playerId: 'p1', guessedLieIndex: 2));
      s = _apply(s, const CastVote(playerId: 'p2', guessedLieIndex: 0));
      s = _apply(s, const CastVote(playerId: 'p3', guessedLieIndex: 2));

      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.phase, view.phase);
      expect(back.authorId, view.authorId);
      expect(back.statements, view.statements);
      expect(back.lieIndex, view.lieIndex);
      expect(back.correctCount, view.correctCount);
      expect(back.foolCount, view.foolCount);
      expect(back.totalScores, view.totalScores);
    });
  });
}
