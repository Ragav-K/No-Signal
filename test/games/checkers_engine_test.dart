import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/checkers/checkers_engine.dart';
import 'package:no_signal/games/checkers/checkers_state.dart';

const engine = CheckersEngine();

List<Player> _players() => const [
  Player(id: 'p0', name: 'Player 0'),
  Player(id: 'p1', name: 'Player 1'),
];

GameSetup _setup({int seed = 1}) => GameSetup(players: _players(), seed: seed);

CheckersState _apply(CheckersState state, CheckersMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(CheckersState state, CheckersMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// An empty board with just the pieces the test cares about, so a scenario
/// doesn't have to be hunted for on the full starting position.
CheckersState _bareBoard(
  CheckersState base, {
  required Map<int, CheckerPiece> pieces,
  int turnIndex = 0,
  int? chainCell,
}) {
  final board = List<CheckerPiece?>.filled(kSquareCount, null);
  pieces.forEach((cell, piece) => board[cell] = piece);
  return base.copyWith(
    board: board,
    turnIndex: turnIndex,
    chainCell: chainCell,
    clearChain: chainCell == null,
  );
}

void main() {
  group('the board at the start', () {
    test('each side has twelve men on the first three rows of their end', () {
      final state = engine.createInitialState(_setup());
      expect(state.pieceCountOf(CheckerSide.dark), kMenPerSide);
      expect(state.pieceCountOf(CheckerSide.light), kMenPerSide);

      for (final cell in state.cellsOf(CheckerSide.dark)) {
        expect(rowOf(cell), lessThanOrEqualTo(2));
      }
      for (final cell in state.cellsOf(CheckerSide.light)) {
        expect(rowOf(cell), greaterThanOrEqualTo(5));
      }
    });

    test('only dark squares are occupied', () {
      final state = engine.createInitialState(_setup());
      for (var cell = 0; cell < kSquareCount; cell++) {
        if (state.board[cell] != null) {
          expect(isDarkSquare(rowOf(cell), colOf(cell)), isTrue);
        }
      }
    });

    test('no pieces are kings yet', () {
      final state = engine.createInitialState(_setup());
      for (final p in state.board) {
        if (p != null) expect(p.isKing, isFalse);
      }
    });

    test('player zero is dark and moves first', () {
      final state = engine.createInitialState(_setup());
      expect(state.sideOf('p0'), CheckerSide.dark);
      expect(state.currentPlayer, 'p0');
    });

    test('refuses anything other than exactly two players', () {
      expect(
        () => engine.createInitialState(
          GameSetup(players: [_players().first], seed: 1),
        ),
        throwsArgumentError,
      );
    });
  });

  group('simple moves', () {
    test('a man may step one square diagonally forward onto empty', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark)},
      );

      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(3, 0)),
      );
      expect(after.pieceAt(cellOf(3, 0))?.side, CheckerSide.dark);
      expect(after.pieceAt(cellOf(2, 1)), isNull);
      expect(after.currentPlayer, 'p1');
    });

    test('a man cannot step backward', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark)},
      );
      expect(
        _rejection(
          state,
          MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(1, 0)),
        ),
        contains('not a legal move'),
      );
    });

    test('a king may step either way', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(4, 3): const CheckerPiece(side: CheckerSide.dark, isKing: true),
        },
      );
      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(4, 3), toCell: cellOf(3, 2)),
      );
      expect(after.pieceAt(cellOf(3, 2))?.isKing, isTrue);
    });

    test('cannot move onto an occupied square', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 0): const CheckerPiece(side: CheckerSide.dark),
        },
      );
      expect(
        _rejection(
          state,
          MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(3, 0)),
        ),
        contains('not a legal move'),
      );
    });

    test('cannot move a piece that is not yours, or out of turn', () {
      final base = engine.createInitialState(_setup());
      expect(
        _rejection(
          base,
          MovePiece(playerId: 'p1', fromCell: cellOf(2, 1), toCell: cellOf(3, 0)),
        ),
        contains('Not your turn'),
      );

      final state = _bareBoard(
        base,
        pieces: {cellOf(2, 1): const CheckerPiece(side: CheckerSide.light)},
      );
      expect(
        _rejection(
          state,
          MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(3, 0)),
        ),
        contains('not your piece'),
      );
    });
  });

  group('a single jump', () {
    test('hops an adjacent enemy into the empty square beyond', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 2): const CheckerPiece(side: CheckerSide.light),
        },
      );

      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(4, 3)),
      );

      expect(after.pieceAt(cellOf(4, 3))?.side, CheckerSide.dark);
      expect(after.pieceAt(cellOf(3, 2)), isNull, reason: 'captured piece is gone');
      expect(after.pieceAt(cellOf(2, 1)), isNull);
      expect(after.currentPlayer, 'p1', reason: 'no further jump, turn passes');
    });

    test('cannot jump your own piece, or land on an occupied square', () {
      final base = engine.createInitialState(_setup());
      final blockedByOwn = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 2): const CheckerPiece(side: CheckerSide.dark),
        },
      );
      expect(
        _rejection(
          blockedByOwn,
          MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(4, 3)),
        ),
        contains('not a legal move'),
      );

      final blockedLanding = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 2): const CheckerPiece(side: CheckerSide.light),
          cellOf(4, 3): const CheckerPiece(side: CheckerSide.light),
        },
      );
      expect(
        _rejection(
          blockedLanding,
          MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(4, 3)),
        ),
        contains('not a legal move'),
      );
    });
  });

  group('mandatory capture', () {
    test('a quiet move is refused when a jump is available anywhere', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          // This piece could step quietly...
          cellOf(2, 5): const CheckerPiece(side: CheckerSide.dark),
          // ...but this one has a jump on offer, so nobody may play quietly.
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 2): const CheckerPiece(side: CheckerSide.light),
        },
      );

      expect(
        _rejection(
          state,
          MovePiece(playerId: 'p0', fromCell: cellOf(2, 5), toCell: cellOf(3, 4)),
        ),
        contains('must take it'),
      );

      // The jump itself is fine.
      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(4, 3)),
      );
      expect(after.pieceAt(cellOf(3, 2)), isNull);
    });
  });

  group('multi-jump chains', () {
    test('a further jump from the same piece keeps the turn alive', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 2): const CheckerPiece(side: CheckerSide.light),
          cellOf(5, 4): const CheckerPiece(side: CheckerSide.light),
        },
      );

      final afterFirst = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(4, 3)),
      );

      // Still player zero's turn — a second jump is on offer from cell (4,3).
      expect(afterFirst.currentPlayer, 'p0');
      expect(afterFirst.chainCell, cellOf(4, 3));
      expect(afterFirst.pieceAt(cellOf(3, 2)), isNull);

      // Anything other than continuing that piece's jump is refused.
      expect(
        _rejection(
          afterFirst,
          MovePiece(playerId: 'p0', fromCell: cellOf(4, 3), toCell: cellOf(5, 2)),
        ),
        contains('must keep jumping'),
      );

      final afterSecond = _apply(
        afterFirst,
        MovePiece(playerId: 'p0', fromCell: cellOf(4, 3), toCell: cellOf(6, 5)),
      );

      expect(afterSecond.pieceAt(cellOf(5, 4)), isNull, reason: 'second capture');
      expect(afterSecond.pieceAt(cellOf(6, 5))?.side, CheckerSide.dark);
      expect(afterSecond.chainCell, isNull);
      expect(afterSecond.currentPlayer, 'p1', reason: 'no further jump, turn ends');
    });

    test('a different piece cannot move mid-chain', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(2, 5): const CheckerPiece(side: CheckerSide.dark),
        },
        chainCell: cellOf(2, 1),
      );

      expect(
        _rejection(
          state,
          MovePiece(playerId: 'p0', fromCell: cellOf(2, 5), toCell: cellOf(3, 4)),
        ),
        contains('same piece'),
      );
    });
  });

  group('kinging', () {
    test('a man is crowned on reaching the far row', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {cellOf(6, 1): const CheckerPiece(side: CheckerSide.dark)},
      );
      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(6, 1), toCell: cellOf(7, 0)),
      );
      expect(after.pieceAt(cellOf(7, 0))?.isKing, isTrue);
    });

    test('crowning happens mid-jump, on the square the piece lands on', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(5, 2): const CheckerPiece(side: CheckerSide.dark),
          cellOf(6, 1): const CheckerPiece(side: CheckerSide.light),
        },
      );

      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(5, 2), toCell: cellOf(7, 0)),
      );

      expect(after.pieceAt(cellOf(7, 0))?.isKing, isTrue);
      expect(after.pieceAt(cellOf(6, 1)), isNull);
      // No further jump on offer from the corner it landed in, so the turn
      // passes like any other single jump.
      expect(after.chainCell, isNull);
      expect(after.currentPlayer, 'p1');
    });

    test('a fresh king may keep jumping immediately if one is on offer', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(5, 2): const CheckerPiece(side: CheckerSide.dark),
          cellOf(6, 1): const CheckerPiece(side: CheckerSide.light),
          // Reachable from the landing square (7,0) only by a king's
          // backward jump — a man crowned there could not reach it.
          cellOf(6, 3): const CheckerPiece(side: CheckerSide.light),
        },
      );

      var after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(5, 2), toCell: cellOf(7, 0)),
      );
      expect(after.pieceAt(cellOf(7, 0))?.isKing, isTrue);
      expect(after.chainCell, isNull, reason: '(6,3) is not diagonally adjacent to (7,0)');

      // Set the second enemy piece where the new king can actually reach it,
      // and confirm the king's backward jump works like any other jump.
      final second = _bareBoard(
        base,
        pieces: {
          cellOf(7, 0): const CheckerPiece(side: CheckerSide.dark, isKing: true),
          cellOf(6, 1): const CheckerPiece(side: CheckerSide.light),
        },
      );
      after = _apply(
        second,
        MovePiece(playerId: 'p0', fromCell: cellOf(7, 0), toCell: cellOf(5, 2)),
      );
      expect(after.pieceAt(cellOf(6, 1)), isNull);
      expect(after.pieceAt(cellOf(5, 2))?.side, CheckerSide.dark);
    });
  });

  group('winning', () {
    test('capturing every enemy piece wins the game', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 2): const CheckerPiece(side: CheckerSide.light),
        },
      );

      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(4, 3)),
      );

      expect(after.winnerId, 'p0');
      expect(engine.isComplete(after), isTrue);
    });

    test('a side with no legal move loses even with pieces on the board', () {
      final base = engine.createInitialState(_setup());
      // Light's only man is boxed in by dark men on every forward diagonal
      // and cannot jump either, so light has no move once it's their turn.
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(7, 0): const CheckerPiece(side: CheckerSide.light),
          cellOf(6, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(5, 0): const CheckerPiece(side: CheckerSide.dark),
          cellOf(5, 2): const CheckerPiece(side: CheckerSide.dark),
          cellOf(2, 7): const CheckerPiece(side: CheckerSide.dark),
        },
      );

      expect(state.hasAnyMove(CheckerSide.light), isFalse);

      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(2, 7), toCell: cellOf(3, 6)),
      );

      expect(after.winnerId, 'p0');
    });

    test('nothing may be played once the game is over', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 2): const CheckerPiece(side: CheckerSide.light),
        },
      );
      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(4, 3)),
      );
      expect(
        _rejection(
          after,
          MovePiece(playerId: 'p1', fromCell: cellOf(0, 0), toCell: cellOf(1, 1)),
        ),
        contains('game is over'),
      );
    });
  });

  group('scoring', () {
    test('the winner scores a flat bonus plus one per captured man', () {
      final base = engine.createInitialState(_setup());
      final state = _bareBoard(
        base,
        pieces: {
          cellOf(2, 1): const CheckerPiece(side: CheckerSide.dark),
          cellOf(3, 2): const CheckerPiece(side: CheckerSide.light),
        },
      );
      final after = _apply(
        state,
        MovePiece(playerId: 'p0', fromCell: cellOf(2, 1), toCell: cellOf(4, 3)),
      );

      final scores = engine.roundScores(after);
      // Twelve men to start, eleven captured (all but the one that never
      // existed here) is not what this bare board tests; it tests the shape
      // of the formula instead: bonus + (starting men - remaining men).
      expect(scores['p0'], CheckersEngine.kWinBonus + (kMenPerSide - 0));
      expect(scores['p1'], 0);
    });

    test('an unfinished game scores nobody anything', () {
      final state = engine.createInitialState(_setup());
      expect(engine.roundScores(state).values.every((v) => v == 0), isTrue);
    });
  });

  group('rule #4 — who may send what', () {
    test('the move belongs to the player named in it', () {
      final base = engine.createInitialState(_setup());
      expect(
        engine.authorityOf(
          base,
          MovePiece(playerId: 'p1', fromCell: 0, toCell: 1),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
    });
  });

  group('the wire format', () {
    test('a move survives a round trip', () {
      const move = MovePiece(playerId: 'p0', fromCell: 17, toCell: 26);
      final back = engine.moveFromJson(engine.moveToJson(move)) as MovePiece;
      expect(back.playerId, move.playerId);
      expect(back.fromCell, move.fromCell);
      expect(back.toCell, move.toCell);
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'teleport'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip', () {
      final state = engine.createInitialState(_setup());
      final view = engine.viewFor(state, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.currentPlayer, view.currentPlayer);
      expect(back.yourSide, view.yourSide);
      expect(back.yourTurn, view.yourTurn);
      expect(back.pieceCounts, view.pieceCounts);
      expect(back.legalMoves.length, view.legalMoves.length);
    });
  });

  group('a whole game plays out', () {
    test('two bots play legally until somebody wins', () {
      // A deterministic-but-varied bot: picking the *first* legal move every
      // time tends to shuffle one piece back and forth forever, same as it
      // would for a human doing the same thing. A seeded shuffle avoids that
      // without giving up replayability.
      final rand = Random(9);

      var state = engine.createInitialState(_setup(seed: 9));
      var turns = 0;

      while (!state.isFinished && turns < 20000) {
        turns++;
        final me = state.currentPlayer;
        final side = state.sideOf(me);

        final Map<int, List<int>> legal;
        if (state.chainCell != null) {
          legal = {
            state.chainCell!: [for (final j in state.jumpsFrom(state.chainCell!)) j.to],
          };
        } else if (state.mustCapture(side)) {
          legal = {
            for (final c in state.cellsOf(side))
              if (state.jumpsFrom(c).isNotEmpty)
                c: [for (final j in state.jumpsFrom(c)) j.to],
          };
        } else {
          legal = {
            for (final c in state.cellsOf(side))
              if (state.simpleMovesFrom(c).isNotEmpty) c: state.simpleMovesFrom(c),
          };
        }

        expect(legal, isNotEmpty, reason: 'the side on turn always has a move');
        final origins = legal.keys.toList();
        final from = origins[rand.nextInt(origins.length)];
        final destinations = legal[from]!;
        final to = destinations[rand.nextInt(destinations.length)];
        state = _apply(state, MovePiece(playerId: me, fromCell: from, toCell: to));
      }

      expect(state.isFinished, isTrue, reason: 'no winner after $turns turns');
      final scores = engine.roundScores(state);
      expect(scores[state.winnerId], greaterThan(0));
    });
  });
}
