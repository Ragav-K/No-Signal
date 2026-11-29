import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/solo/solo_puzzle_logic.dart';

void main() {
  group('2048', () {
    test('merges each pair only once', () {
      expect(collapse2048Line([2, 2, 2, 2]), [4, 4, 0, 0]);
      expect(collapse2048Line([4, 4, 8, 0]), [8, 8, 0, 0]);
    });

    test('slides complete rows in the requested direction', () {
      final board = [2, 0, 2, 2, 0, 0, 0, 0, 4, 4, 8, 8, 2, 2, 4, 4];
      expect(move2048(board, SlideDirection.left), isTrue);
      expect(board, [4, 2, 0, 0, 0, 0, 0, 0, 8, 16, 0, 0, 4, 8, 0, 0]);
      expect(move2048(board, SlideDirection.left), isFalse);
    });
  });

  group('15-puzzle', () {
    test('generated boards are reachable from the solved board', () {
      for (var seed = 0; seed < 50; seed++) {
        final board = shuffledSolvableFifteen(Random(seed));
        expect(board.toSet(), Set.of(List.generate(16, (index) => index)));

        final inversions = <int>[
          for (final value in board)
            if (value != 0) value,
        ];
        var inversionCount = 0;
        for (var i = 0; i < inversions.length; i++) {
          for (var j = i + 1; j < inversions.length; j++) {
            if (inversions[i] > inversions[j]) inversionCount++;
          }
        }
        final blankRowFromBottom = 4 - board.indexOf(0) ~/ 4;
        expect((inversionCount + blankRowFromBottom).isOdd, isTrue);
      }
    });

    test('does not allow a tile to wrap across rows', () {
      final board = List.generate(16, (index) => (index + 1) % 16);
      board[15] = board[3];
      board[3] = 0;
      expect(moveFifteenTile(board, 4), isFalse);
    });
  });

  group('6x6 Sudoku', () {
    test('generated solution satisfies rows, columns and 2x3 boxes', () {
      for (var shift = 0; shift < 6; shift++) {
        expect(isSolvedSudokuSix(sudokuSixSolution(shift: shift)), isTrue);
      }
    });

    test('rejects a board with valid rows but invalid columns', () {
      final invalid = List.generate(36, (index) => index % 6 + 1);
      expect(isSolvedSudokuSix(invalid), isFalse);
    });
  });

  group('Minesweeper', () {
    test('counts adjacent mines without wrapping around board edges', () {
      final counts = mineNeighbourCounts(4, {3});
      expect(counts[3], -1);
      expect(counts[2], 1);
      expect(counts[6], 1);
      expect(counts[7], 1);
      expect(counts[4], 0);
    });

    test('empty-region reveal never reveals a mine', () {
      final counts = mineNeighbourCounts(4, {15});
      final revealed = revealMinesweeperRegion(counts, 4, 0);
      expect(revealed, isNot(contains(15)));
      expect(revealed, contains(0));
      expect(revealed.length, 15);
    });
  });

  test('Lights Out boards are generated from legal presses', () {
    for (var seed = 0; seed < 20; seed++) {
      final board = solvableLightsBoard(Random(seed), 4);
      expect(board, hasLength(16));
      expect(board.every((value) => value == 0 || value == 1), isTrue);
      expect(board.any((value) => value == 1), isTrue);
    }
  });
}
