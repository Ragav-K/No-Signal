// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// A 3x3 board, cells numbered 0–8 left-to-right, top-to-bottom:
///
/// ```
///  0 1 2
///  3 4 5
///  6 7 8
/// ```
const kBoardSize = 9;

/// Every line that wins the game: three rows, three columns, two diagonals.
const List<List<int>> kWinningLines = [
  [0, 1, 2],
  [3, 4, 5],
  [6, 7, 8],
  [0, 3, 6],
  [1, 4, 7],
  [2, 5, 8],
  [0, 4, 8],
  [2, 4, 6],
];

/// The two marks. First seated player is always X, so who goes first is
/// decided once, at deal time, the same way Ludo hands out colours in seat
/// order — nobody has to negotiate it at the table.
enum Mark { x, o }

extension MarkLabel on Mark {
  String get label => switch (this) {
    Mark.x => 'X',
    Mark.o => 'O',
  };
}

/// The whole board, plus whose turn it is.
///
/// `cells[i]` is null for an empty square, otherwise the id of the player who
/// claimed it. Storing the player id rather than the [Mark] means the winner
/// can be read straight off the board without a second lookup through
/// [marks] — useful for [winningLine] and for the UI, which wants "whose
/// square is this" more often than "which letter is drawn there".
class TicTacToeState {
  final List<PlayerId?> cells;

  final List<PlayerId> playerOrder;

  /// Which mark each player plays. Fixed for the whole round.
  final Map<PlayerId, Mark> marks;

  final int turnIndex;

  /// Set once three-in-a-row appears. Null while the game is still open.
  final PlayerId? winnerId;

  /// The three cells that won it, for the UI to highlight. Empty until
  /// somebody wins.
  final List<int> winningLine;

  /// True once the board is full and nobody has won.
  final bool isDraw;

  const TicTacToeState({
    required this.cells,
    required this.playerOrder,
    required this.marks,
    required this.turnIndex,
    this.winnerId,
    this.winningLine = const [],
    this.isDraw = false,
  });

  TicTacToeState copyWith({
    List<PlayerId?>? cells,
    int? turnIndex,
    PlayerId? winnerId,
    List<int>? winningLine,
    bool? isDraw,
  }) => TicTacToeState(
    cells: cells ?? this.cells,
    playerOrder: playerOrder,
    marks: marks,
    turnIndex: turnIndex ?? this.turnIndex,
    winnerId: winnerId ?? this.winnerId,
    winningLine: winningLine ?? this.winningLine,
    isDraw: isDraw ?? this.isDraw,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  bool get isFinished => winnerId != null || isDraw;

  Mark markOf(PlayerId id) => marks[id]!;

  bool get isFull => cells.every((c) => c != null);

  /// Finds three-in-a-row belonging to a single player, or null if there is
  /// none yet.
  ///
  /// Pure lookup over [kWinningLines] — nine cells and eight lines is cheap
  /// enough to just check them all after every move rather than track
  /// anything incrementally.
  static ({PlayerId winner, List<int> line})? findWinner(
    List<PlayerId?> cells,
  ) {
    for (final line in kWinningLines) {
      final a = cells[line[0]];
      if (a == null) continue;
      if (cells[line[1]] == a && cells[line[2]] == a) {
        return (winner: a, line: line);
      }
    }
    return null;
  }
}

/// The only move: claim a cell.
sealed class TicTacToeMove {
  const TicTacToeMove();
}

/// Put your mark on [cellIndex].
final class PlaceMark extends TicTacToeMove {
  final PlayerId playerId;
  final int cellIndex;
  const PlaceMark({required this.playerId, required this.cellIndex});
}

/// What one player is allowed to know.
///
/// Like Ludo, a Tic-Tac-Toe board is face up — there is nothing to hide, so
/// the view carries the whole board. The only fields that differ between two
/// players are [yourTurn] and [yourMark].
class TicTacToeView {
  final List<PlayerId?> cells;
  final List<PlayerId> playerOrder;
  final Map<PlayerId, Mark> marks;

  final PlayerId currentPlayer;
  final bool yourTurn;
  final Mark yourMark;

  final PlayerId? winnerId;
  final List<int> winningLine;
  final bool isDraw;

  const TicTacToeView({
    required this.cells,
    required this.playerOrder,
    required this.marks,
    required this.currentPlayer,
    required this.yourTurn,
    required this.yourMark,
    required this.winnerId,
    required this.winningLine,
    required this.isDraw,
  });

  bool get isFinished => winnerId != null || isDraw;
}
