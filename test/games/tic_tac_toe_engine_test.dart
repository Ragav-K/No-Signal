import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/tic_tac_toe/tic_tac_toe_engine.dart';
import 'package:no_signal/games/tic_tac_toe/tic_tac_toe_state.dart';

const engine = TicTacToeEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 2, int seed = 1}) =>
    GameSetup(players: _players(players), seed: seed);

TicTacToeState _apply(TicTacToeState state, TicTacToeMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejectionOf(TicTacToeState state, TicTacToeMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move unexpectedly accepted'),
    MoveRejected(:final reason) => reason,
  };
}

void main() {
  group('dealing', () {
    test('needs exactly two players', () {
      expect(
        () => engine.createInitialState(_setup(players: 3)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        returnsNormally,
      );
    });

    test('initial state: empty board, p0 is X and moves first', () {
      final s = engine.createInitialState(_setup());

      expect(s.cells, everyElement(isNull));
      expect(s.markOf('p0'), Mark.x);
      expect(s.markOf('p1'), Mark.o);
      expect(s.currentPlayer, 'p0');
      expect(s.isFinished, isFalse);
      expect(s.winnerId, isNull);
      expect(s.isDraw, isFalse);
    });
  });

  group('legal move rejection', () {
    test('rejects a move from the player not on turn', () {
      final s = engine.createInitialState(_setup());
      final reason = _rejectionOf(
        s,
        const PlaceMark(playerId: 'p1', cellIndex: 0),
      );
      expect(reason, contains('Not your turn'));
    });

    test('rejects claiming an already-occupied cell', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 4));

      final reason = _rejectionOf(
        s,
        const PlaceMark(playerId: 'p1', cellIndex: 4),
      );
      expect(reason, contains('already taken'));
    });

    test('rejects any move once the game is over', () {
      var s = engine.createInitialState(_setup());
      // p0 (X) wins the top row: 0,1,2.
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 0));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 3));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 1));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 4));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 2));

      expect(s.isFinished, isTrue);
      final reason = _rejectionOf(
        s,
        const PlaceMark(playerId: 'p1', cellIndex: 5),
      );
      expect(reason, contains('over'));
    });
  });

  group('win detection', () {
    test('detects a row win', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 0));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 3));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 1));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 4));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 2));

      expect(s.winnerId, 'p0');
      expect(s.winningLine, [0, 1, 2]);
      expect(s.isDraw, isFalse);
    });

    test('detects a column win', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 0));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 1));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 3));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 2));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 6));

      expect(s.winnerId, 'p0');
      expect(s.winningLine, [0, 3, 6]);
    });

    test('detects a diagonal win', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 0));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 1));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 4));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 2));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 8));

      expect(s.winnerId, 'p0');
      expect(s.winningLine, [0, 4, 8]);
    });
  });

  group('draw detection', () {
    test('a full board with no line is a draw', () {
      var s = engine.createInitialState(_setup());
      // X O X
      // X O O
      // O X X
      const moves = [
        (p: 'p0', c: 0), // X
        (p: 'p1', c: 1), // O
        (p: 'p0', c: 2), // X
        (p: 'p1', c: 4), // O
        (p: 'p0', c: 3), // X
        (p: 'p1', c: 5), // O
        (p: 'p0', c: 7), // X
        (p: 'p1', c: 6), // O
        (p: 'p0', c: 8), // X
      ];

      for (final m in moves) {
        s = _apply(s, PlaceMark(playerId: m.p, cellIndex: m.c));
      }

      expect(s.isDraw, isTrue);
      expect(s.winnerId, isNull);
      expect(s.isFinished, isTrue);
    });
  });

  group('roundScores', () {
    test('winner gets 3, loser gets 0', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 0));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 3));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 1));
      s = _apply(s, const PlaceMark(playerId: 'p1', cellIndex: 4));
      s = _apply(s, const PlaceMark(playerId: 'p0', cellIndex: 2));

      final scores = engine.roundScores(s);
      expect(scores['p0'], 3);
      expect(scores['p1'], 0);
    });

    test('a draw gives both players 1', () {
      var s = engine.createInitialState(_setup());
      const moves = [
        (p: 'p0', c: 0),
        (p: 'p1', c: 1),
        (p: 'p0', c: 2),
        (p: 'p1', c: 4),
        (p: 'p0', c: 3),
        (p: 'p1', c: 5),
        (p: 'p0', c: 7),
        (p: 'p1', c: 6),
        (p: 'p0', c: 8),
      ];
      for (final m in moves) {
        s = _apply(s, PlaceMark(playerId: m.p, cellIndex: m.c));
      }

      final scores = engine.roundScores(s);
      expect(scores['p0'], 1);
      expect(scores['p1'], 1);
    });

    test('an unfinished game scores nobody', () {
      final s = engine.createInitialState(_setup());
      final scores = engine.roundScores(s);
      expect(scores['p0'], 0);
      expect(scores['p1'], 0);
    });
  });

  group('authority', () {
    test('a placement belongs to the player named in it', () {
      final s = engine.createInitialState(_setup());
      final authority = engine.authorityOf(
        s,
        const PlaceMark(playerId: 'p1', cellIndex: 0),
      );
      expect(authority, isA<AuthoredBy>());
      expect((authority as AuthoredBy).playerId, 'p1');
    });
  });
}
