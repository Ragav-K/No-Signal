// PURE DART. Rules for the Nonogram, Flow, Sudoku and 2048 solo puzzles.
import 'dart:math';

// --- Nonogram ------------------------------------------------------------

/// Lengths of the filled runs in a line, as printed beside a nonogram.
List<int> lineClue(Iterable<bool> line) {
  final runs = <int>[];
  var run = 0;
  for (final filled in line) {
    if (filled) {
      run++;
    } else if (run > 0) {
      runs.add(run);
      run = 0;
    }
  }
  if (run > 0) runs.add(run);
  return runs.isEmpty ? [0] : runs;
}

List<List<int>> rowClues(List<bool> cells, int side) => [
  for (var r = 0; r < side; r++)
    lineClue([for (var c = 0; c < side; c++) cells[r * side + c]]),
];

List<List<int>> columnClues(List<bool> cells, int side) => [
  for (var c = 0; c < side; c++)
    lineClue([for (var r = 0; r < side; r++) cells[r * side + c]]),
];

/// Any picture that satisfies every clue counts, not just the original.
bool matchesClues(List<bool> cells, List<bool> picture, int side) =>
    rowClues(cells, side).toString() == rowClues(picture, side).toString() &&
    columnClues(cells, side).toString() ==
        columnClues(picture, side).toString();

// --- Flow ----------------------------------------------------------------

bool _adjacent(int a, int b, int side) =>
    (a ~/ side - b ~/ side).abs() + (a % side - b % side).abs() == 1;

/// Cuts a random walk through every square into [colours] pieces. Their ends
/// become the dots, so every board is solvable with the grid completely full.
List<List<int>> generateFlow(Random random, {int side = 5, int colours = 5}) {
  // Start with a zigzag, then repeatedly "backbite": join one end to a
  // neighbour and break the loop that makes, which keeps a single path.
  var path = [
    for (var r = 0; r < side; r++)
      for (var c = 0; c < side; c++) r * side + (r.isEven ? c : side - 1 - c),
  ];
  for (var i = 0; i < side * side * 20; i++) {
    if (random.nextBool()) path = path.reversed.toList();
    final head = path.first;
    final joins = [
      for (var j = 2; j < path.length; j++)
        if (_adjacent(head, path[j], side)) j,
    ];
    if (joins.isEmpty) continue;
    final j = joins[random.nextInt(joins.length)];
    path = [...path.sublist(0, j).reversed, ...path.sublist(j)];
  }

  // Every piece is at least three squares long.
  final lengths = List.filled(colours, 3);
  for (var spare = side * side - 3 * colours; spare > 0; spare--) {
    lengths[random.nextInt(colours)]++;
  }
  var start = 0;
  return [for (final length in lengths) path.sublist(start, start += length)];
}

class FlowBoard {
  final int side;

  /// The two dots for each colour.
  final List<(int, int)> ends;
  late final List<List<int>> paths = List.generate(ends.length, (_) => []);

  FlowBoard(List<List<int>> solution, {this.side = 5})
    : ends = [for (final s in solution) (s.first, s.last)];

  int? dotAt(int cell) {
    for (var i = 0; i < ends.length; i++) {
      if (ends[i].$1 == cell || ends[i].$2 == cell) return i;
    }
    return null;
  }

  int? pathAt(int cell) {
    final i = paths.indexWhere((p) => p.contains(cell));
    return i < 0 ? null : i;
  }

  bool isConnected(int colour) {
    final path = paths[colour];
    if (path.length < 2) return false;
    final (a, b) = ends[colour];
    return (path.first == a && path.last == b) ||
        (path.first == b && path.last == a);
  }

  /// Starts drawing from [cell]. Returns the colour being drawn, if any.
  int? begin(int cell) {
    final dot = dotAt(cell);
    if (dot != null) {
      paths[dot]
        ..clear()
        ..add(cell);
      return dot;
    }
    final on = pathAt(cell);
    if (on != null) _cut(on, paths[on].indexOf(cell) + 1);
    return on;
  }

  void _cut(int colour, int from) =>
      paths[colour].removeRange(from, paths[colour].length);

  /// Drags the line of [colour] into a neighbouring [cell].
  void extend(int colour, int cell) {
    final path = paths[colour];
    if (path.isEmpty) return;
    final back = path.indexOf(cell);
    if (back >= 0) {
      _cut(colour, back + 1);
      return;
    }
    final dot = dotAt(cell);
    if (isConnected(colour) ||
        !_adjacent(path.last, cell, side) ||
        (dot != null && dot != colour)) {
      return;
    }
    // Drawing over another line breaks it.
    final other = pathAt(cell);
    if (other != null) _cut(other, paths[other].indexOf(cell));
    path.add(cell);
  }

  bool get isSolved =>
      List.generate(ends.length, isConnected).every((c) => c) &&
      paths.fold(0, (n, p) => n + p.length) == side * side;
}

// --- Sudoku --------------------------------------------------------------

/// Filled squares of a 6x6 grid that repeat a number in their row, column or
/// 2x3 box.
Set<int> sudokuSixConflicts(List<int> board) {
  final bad = <int>{};
  for (var a = 0; a < 36; a++) {
    for (var b = a + 1; b < 36; b++) {
      if (board[a] == 0 || board[a] != board[b]) continue;
      final sameRow = a ~/ 6 == b ~/ 6;
      final sameColumn = a % 6 == b % 6;
      final sameBox = a ~/ 12 == b ~/ 12 && (a % 6) ~/ 3 == (b % 6) ~/ 3;
      if (sameRow || sameColumn || sameBox) bad.addAll([a, b]);
    }
  }
  return bad;
}

// --- 2048 ----------------------------------------------------------------

/// Puts a 2 (or now and then a 4) on a random empty square.
void spawn2048(List<int> board, Random random) {
  final empty = [
    for (var i = 0; i < board.length; i++)
      if (board[i] == 0) i,
  ];
  if (empty.isEmpty) return;
  board[empty[random.nextInt(empty.length)]] = random.nextInt(10) == 0 ? 4 : 2;
}

/// No empty square and no two equal neighbours.
bool isStuck2048(List<int> board) {
  for (var i = 0; i < 16; i++) {
    if (board[i] == 0) return false;
    if (i % 4 < 3 && board[i] == board[i + 1]) return false;
    if (i < 12 && board[i] == board[i + 4]) return false;
  }
  return true;
}
