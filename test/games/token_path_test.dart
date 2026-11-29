import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/games/snakes/snakes_table.dart';
import 'package:no_signal/solo/solo_puzzle_logic.dart';

void main() {
  test('a snake or ladder is taken after walking the throw', () {
    expect(snakesPath(from: 1, to: 14, roll: 3), [2, 3, 4, 14]);
    expect(snakesPath(from: 10, to: 12, roll: 2), [11, 12]);
  });

  test('the line game AI wins before it blocks', () {
    int pick(List<int> board) => chooseLineGameMove(
      board: board,
      lines: const [
        [0, 1, 2],
        [3, 4, 5],
      ],
      moves: [
        for (var i = 0; i < 9; i++)
          if (board[i] == 0) i,
      ],
      columns: 3,
      random: Random(1),
    );
    expect(pick([1, 1, 0, 2, 2, 0, 0, 0, 0]), 5);
    expect(pick([1, 1, 0, 2, 0, 0, 0, 0, 0]), 2);
  });
}
