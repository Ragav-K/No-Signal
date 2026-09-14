// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// Board dimensions. Seven wide, six tall — the dimensions everybody already
/// knows from the physical game.
const kColumns = 7;
const kRows = 6;

/// One of the two seats. Stored as a colour rather than a [PlayerId] on the
/// board itself so a disc is a single byte-ish value instead of a string, and
/// so [ConnectFourState.colours] is the one place a seat maps to a player.
enum ConnectFourDisc { red, yellow }

extension ConnectFourDiscInfo on ConnectFourDisc {
  String get label => switch (this) {
    ConnectFourDisc.red => 'Red',
    ConnectFourDisc.yellow => 'Yellow',
  };

  ConnectFourDisc get other => switch (this) {
    ConnectFourDisc.red => ConnectFourDisc.yellow,
    ConnectFourDisc.yellow => ConnectFourDisc.red,
  };
}

/// One player's 7x6 board.
///
/// Stored as a flat list of length [kColumns] * [kRows] rather than a list of
/// lists — a single immutable list is cheaper to copy (one `List.of` per
/// move, not seven), and [cellAt]/[_indexOf] keep every other file thinking
/// in (column, row) coordinates anyway.
///
/// Row 0 is the bottom of the board — where a dropped disc first tries to
/// land — and row [kRows] - 1 is the top. That matches how a person describes
/// the game ("it landed on the bottom row") better than screen coordinates
/// would.
class ConnectFourState {
  final List<PlayerId> playerOrder;

  /// Which colour each player is dropping.
  final Map<PlayerId, ConnectFourDisc> colours;

  /// Flat board, index = column * kRows + row. Null means empty.
  final List<ConnectFourDisc?> cells;

  final int turnIndex;

  final PlayerId? winnerId;

  /// The four winning cells, for the UI to highlight. Empty until somebody
  /// wins.
  final List<(int col, int row)> winningLine;

  final bool isDraw;

  const ConnectFourState({
    required this.playerOrder,
    required this.colours,
    required this.cells,
    required this.turnIndex,
    this.winnerId,
    this.winningLine = const [],
    this.isDraw = false,
  });

  ConnectFourState copyWith({
    List<ConnectFourDisc?>? cells,
    int? turnIndex,
    PlayerId? winnerId,
    List<(int col, int row)>? winningLine,
    bool? isDraw,
  }) => ConnectFourState(
    playerOrder: playerOrder,
    colours: colours,
    cells: cells ?? this.cells,
    turnIndex: turnIndex ?? this.turnIndex,
    winnerId: winnerId ?? this.winnerId,
    winningLine: winningLine ?? this.winningLine,
    isDraw: isDraw ?? this.isDraw,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  bool get isFinished => winnerId != null || isDraw;

  ConnectFourDisc colourOf(PlayerId id) => colours[id]!;

  int _indexOf(int col, int row) => col * kRows + row;

  ConnectFourDisc? cellAt(int col, int row) {
    if (col < 0 || col >= kColumns || row < 0 || row >= kRows) return null;
    return cells[_indexOf(col, row)];
  }

  /// The row a disc dropped into [col] would land on, or null if the column
  /// is already full to the top.
  int? landingRow(int col) {
    for (var row = 0; row < kRows; row++) {
      if (cellAt(col, row) == null) return row;
    }
    return null;
  }

  bool isColumnFull(int col) => landingRow(col) == null;

  bool get boardFull => List.generate(kColumns, (c) => c).every(isColumnFull);

  /// The four cells of a winning line through ([col], [row]) for [disc], or
  /// null if none of the four directions connects four.
  ///
  /// Checked from the cell that was just dropped rather than scanning the
  /// whole board — cheaper, and it is the only cell that could possibly have
  /// just completed a line.
  List<(int col, int row)>? winningLineThrough(
    int col,
    int row,
    ConnectFourDisc disc,
  ) {
    const directions = [
      (1, 0), // horizontal
      (0, 1), // vertical
      (1, 1), // diagonal /
      (1, -1), // diagonal \
    ];

    for (final (dc, dr) in directions) {
      final line = <(int, int)>[(col, row)];

      // Walk outward from the dropped cell in both directions along this
      // axis, rather than checking every possible 4-window — a disc can only
      // ever be part of a line that passes through where it landed.
      for (final sign in [1, -1]) {
        var c = col + dc * sign;
        var r = row + dr * sign;
        while (cellAt(c, r) == disc) {
          line.add((c, r));
          c += dc * sign;
          r += dr * sign;
        }
      }

      if (line.length >= 4) {
        line.sort((a, b) {
          final byCol = a.$1.compareTo(b.$1);
          return byCol != 0 ? byCol : a.$2.compareTo(b.$2);
        });
        return line.take(4).toList();
      }
    }

    return null;
  }
}

/// The only move in the game: drop a disc into a column.
sealed class ConnectFourMove {
  const ConnectFourMove();
}

final class DropDisc extends ConnectFourMove {
  final PlayerId playerId;
  final int column;
  const DropDisc({required this.playerId, required this.column});
}

/// What one player is allowed to know.
///
/// Another face-up board, same as Ludo: nothing about Connect Four is
/// hidden, so the view carries the whole grid. The fields that differ
/// between two players' views are only [yourTurn] and [yourColour].
class ConnectFourView {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, ConnectFourDisc> colours;
  final List<ConnectFourDisc?> cells;

  final PlayerId currentPlayer;
  final bool yourTurn;
  final ConnectFourDisc yourColour;

  final PlayerId? winnerId;
  final List<(int col, int row)> winningLine;
  final bool isDraw;

  const ConnectFourView({
    required this.playerOrder,
    required this.colours,
    required this.cells,
    required this.currentPlayer,
    required this.yourTurn,
    required this.yourColour,
    this.winnerId,
    this.winningLine = const [],
    this.isDraw = false,
  });

  ConnectFourDisc? cellAt(int col, int row) {
    if (col < 0 || col >= kColumns || row < 0 || row >= kRows) return null;
    return cells[col * kRows + row];
  }
}
