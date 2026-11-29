import 'dart:math';

enum SlideDirection { up, down, left, right }

List<int> collapse2048Line(List<int> line) {
  final values = line.where((value) => value != 0).toList();
  final merged = <int>[];
  for (var index = 0; index < values.length; index++) {
    if (index + 1 < values.length && values[index] == values[index + 1]) {
      merged.add(values[index] * 2);
      index++;
    } else {
      merged.add(values[index]);
    }
  }
  return [...merged, ...List.filled(line.length - merged.length, 0)];
}

bool move2048(List<int> board, SlideDirection direction) {
  final before = List<int>.of(board);
  const side = 4;
  for (var lineIndex = 0; lineIndex < side; lineIndex++) {
    final indices = switch (direction) {
      SlideDirection.left => [
        for (var c = 0; c < side; c++) lineIndex * side + c,
      ],
      SlideDirection.right => [
        for (var c = side - 1; c >= 0; c--) lineIndex * side + c,
      ],
      SlideDirection.up => [
        for (var r = 0; r < side; r++) r * side + lineIndex,
      ],
      SlideDirection.down => [
        for (var r = side - 1; r >= 0; r--) r * side + lineIndex,
      ],
    };
    final collapsed = collapse2048Line([
      for (final index in indices) board[index],
    ]);
    for (var offset = 0; offset < indices.length; offset++) {
      board[indices[offset]] = collapsed[offset];
    }
  }
  for (var index = 0; index < board.length; index++) {
    if (board[index] != before[index]) return true;
  }
  return false;
}

bool areOrthogonalNeighbours(int a, int b, int side) {
  final rowDistance = (a ~/ side - b ~/ side).abs();
  final columnDistance = (a % side - b % side).abs();
  return rowDistance + columnDistance == 1;
}

List<int> shuffledSolvableFifteen(Random random, {int moves = 180}) {
  final board = List.generate(16, (index) => (index + 1) % 16);
  var empty = 15;
  var previousEmpty = -1;

  for (var move = 0; move < moves; move++) {
    final neighbours = [
      for (var index = 0; index < board.length; index++)
        if (areOrthogonalNeighbours(index, empty, 4) && index != previousEmpty)
          index,
    ];
    final chosen = neighbours[random.nextInt(neighbours.length)];
    board[empty] = board[chosen];
    board[chosen] = 0;
    previousEmpty = empty;
    empty = chosen;
  }
  return board;
}

bool moveFifteenTile(List<int> board, int index) {
  final empty = board.indexOf(0);
  if (!areOrthogonalNeighbours(index, empty, 4)) return false;
  board[empty] = board[index];
  board[index] = 0;
  return true;
}

bool isSolvedFifteen(List<int> board) {
  for (var index = 0; index < 15; index++) {
    if (board[index] != index + 1) return false;
  }
  return board[15] == 0;
}

List<int> sudokuSixSolution({int shift = 0}) => List.generate(36, (index) {
  final row = index ~/ 6;
  final column = index % 6;
  return (column + row * 3 + row ~/ 2 + shift) % 6 + 1;
});

bool isSolvedSudokuSix(List<int> board) {
  if (board.length != 36 || board.any((value) => value < 1 || value > 6)) {
    return false;
  }
  const expected = {1, 2, 3, 4, 5, 6};
  for (var row = 0; row < 6; row++) {
    if (board.skip(row * 6).take(6).toSet().difference(expected).isNotEmpty ||
        board.skip(row * 6).take(6).toSet().length != 6) {
      return false;
    }
  }
  for (var column = 0; column < 6; column++) {
    if ({for (var row = 0; row < 6; row++) board[row * 6 + column]}.length !=
        6) {
      return false;
    }
  }
  for (var boxRow = 0; boxRow < 3; boxRow++) {
    for (var boxColumn = 0; boxColumn < 2; boxColumn++) {
      final values = <int>{};
      for (var row = 0; row < 2; row++) {
        for (var column = 0; column < 3; column++) {
          values.add(board[(boxRow * 2 + row) * 6 + boxColumn * 3 + column]);
        }
      }
      if (values.length != 6) return false;
    }
  }
  return true;
}

List<int> mineNeighbourCounts(int side, Set<int> mines) {
  return List.generate(side * side, (index) {
    if (mines.contains(index)) return -1;
    final row = index ~/ side;
    final column = index % side;
    var count = 0;
    for (var rowDelta = -1; rowDelta <= 1; rowDelta++) {
      for (var columnDelta = -1; columnDelta <= 1; columnDelta++) {
        if (rowDelta == 0 && columnDelta == 0) continue;
        final otherRow = row + rowDelta;
        final otherColumn = column + columnDelta;
        if (otherRow >= 0 &&
            otherRow < side &&
            otherColumn >= 0 &&
            otherColumn < side &&
            mines.contains(otherRow * side + otherColumn)) {
          count++;
        }
      }
    }
    return count;
  });
}

Set<int> revealMinesweeperRegion(List<int> counts, int side, int start) {
  if (counts[start] < 0) return {start};
  final revealed = <int>{};
  final pending = <int>[start];
  while (pending.isNotEmpty) {
    final index = pending.removeLast();
    if (!revealed.add(index) || counts[index] != 0) continue;
    final row = index ~/ side;
    final column = index % side;
    for (var rowDelta = -1; rowDelta <= 1; rowDelta++) {
      for (var columnDelta = -1; columnDelta <= 1; columnDelta++) {
        final otherRow = row + rowDelta;
        final otherColumn = column + columnDelta;
        if (otherRow >= 0 &&
            otherRow < side &&
            otherColumn >= 0 &&
            otherColumn < side) {
          final other = otherRow * side + otherColumn;
          if (counts[other] >= 0 && !revealed.contains(other)) {
            pending.add(other);
          }
        }
      }
    }
  }
  return revealed;
}

void pressLight(List<int> cells, int side, int index) {
  final row = index ~/ side;
  final column = index % side;
  for (final delta in const [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]) {
    final targetRow = row + delta.$1;
    final targetColumn = column + delta.$2;
    if (targetRow >= 0 &&
        targetRow < side &&
        targetColumn >= 0 &&
        targetColumn < side) {
      final target = targetRow * side + targetColumn;
      cells[target] = 1 - cells[target];
    }
  }
}

List<int> solvableLightsBoard(Random random, int side) {
  final board = List.filled(side * side, 0);
  for (var index = 0; index < board.length; index++) {
    if (random.nextBool()) pressLight(board, side, index);
  }
  if (board.every((value) => value == 0)) pressLight(board, side, 0);
  return board;
}

/// The AI's pick from [moves]: win now if possible, otherwise block the
/// player, otherwise stay close to the centre.
int chooseLineGameMove({
  required List<int> board,
  required List<List<int>> lines,
  required List<int> moves,
  required int columns,
  required Random random,
}) {
  for (final side in const [2, 1]) {
    for (final move in moves) {
      final completes = lines.any(
        (line) =>
            line.contains(move) &&
            line.every((i) => i == move || board[i] == side),
      );
      if (completes) return move;
    }
  }
  final rows = board.length ~/ columns;
  double distance(int i) =>
      (i % columns - (columns - 1) / 2).abs() +
      (i ~/ columns - (rows - 1) / 2).abs();
  final best = moves.map(distance).reduce(min);
  final central = [
    for (final move in moves)
      if (distance(move) == best) move,
  ];
  return central[random.nextInt(central.length)];
}
