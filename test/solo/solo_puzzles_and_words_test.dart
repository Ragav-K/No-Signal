import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/solo/puzzles/puzzle_logic.dart';
import 'package:no_signal/solo/solo_game_screen.dart';
import 'package:no_signal/solo/words/word_logic.dart';
import 'package:no_signal/theme.dart';

void main() {
  test('wordle only marks a repeated letter as often as it appears', () {
    expect(scoreGuess('APPLE', 'PPPPP'), [
      Mark.absent,
      Mark.correct,
      Mark.correct,
      Mark.absent,
      Mark.absent,
    ]);
    expect(
      scoreGuess('BREAD', 'EERIE').where((m) => m != Mark.absent),
      hasLength(2),
    );
  });

  test('the word list is five capital letters, with no repeats', () {
    for (final word in kFiveLetterWords) {
      expect(word, matches(r'^[A-Z]{5}$'));
    }
    expect(kFiveLetterWords.toSet(), hasLength(kFiveLetterWords.length));
  });

  test('crossword answers fit the grid and agree where they cross', () {
    for (final puzzle in kCrosswords) {
      final cells = <int, String>{};
      for (final word in puzzle) {
        for (var i = 0; i < word.answer.length; i++) {
          expect(
            word.column + (word.across ? i : 0),
            lessThan(kCrosswordWidth),
          );
          final cell = word.cellAt(i, kCrosswordWidth);
          expect(cell, lessThan(kCrosswordWidth * kCrosswordHeight));
          expect(
            cells.putIfAbsent(cell, () => word.answer[i]),
            word.answer[i],
            reason: word.answer,
          );
        }
      }
    }
  });

  test('every generated flow board can be solved by drawing its paths', () {
    for (var seed = 0; seed < 100; seed++) {
      final solution = generateFlow(Random(seed));
      expect(solution.expand((p) => p).toSet(), hasLength(25));
      final board = FlowBoard(solution);
      for (var colour = 0; colour < solution.length; colour++) {
        expect(board.begin(solution[colour].first), colour);
        for (final cell in solution[colour].skip(1)) {
          board.extend(colour, cell);
        }
      }
      expect(board.isSolved, isTrue, reason: 'seed $seed');
    }
  });

  test('nonogram clues describe runs', () {
    expect(lineClue([true, true, false, true, false]), [2, 1]);
    expect(lineClue([false, false]), [0]);
  });

  test('sudoku flags repeats in a row, column or box', () {
    final board = List.filled(36, 0)
      ..[0] = 4
      ..[7] = 4;
    expect(sudokuSixConflicts(board), {0, 7});
  });

  test('2048 knows when no move is left', () {
    final stuck = [
      for (var i = 0; i < 16; i++) (i ~/ 4 + i % 4).isEven ? 2 : 4,
    ];
    expect(isStuck2048(stuck), isTrue);
    stuck[0] = 0;
    expect(isStuck2048(stuck), isFalse);
  });

  for (final id in [
    'sudoku',
    '2048',
    'minesweeper',
    'nonogram',
    'fifteen',
    'lights',
    'flow',
    'memory',
    'wordle',
    'anagram',
    'hangman',
    'crossword',
    'yahtzee',
  ]) {
    testWidgets('$id fits a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.sticker(),
          home: SoloGameScreen(gameId: id, title: id, accent: AppTheme.cyan),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
