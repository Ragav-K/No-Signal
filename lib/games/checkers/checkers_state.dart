// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// The two sides of the board. Nothing in this file cares which colour a
/// side is actually drawn as — that's [CheckersModule]'s business — so the
/// names are the plainest ones that won't clash with a real-world colour.
enum CheckerSide { dark, light }

extension CheckerSideInfo on CheckerSide {
  String get label => switch (this) {
    CheckerSide.dark => 'Dark',
    CheckerSide.light => 'Light',
  };

  /// The row direction this side's men advance in. Dark starts at the top
  /// (row 0) and marches down; light starts at the bottom and marches up.
  /// Kings ignore this and may step either way — see [CheckersState.legalStepsFrom].
  int get forwardRowDelta => this == CheckerSide.dark ? 1 : -1;

  /// The row a man of this side is crowned on reaching.
  int get kingRow => this == CheckerSide.dark ? 7 : 0;
}

/// One piece on the board: which side it belongs to, and whether it has
/// been crowned.
class CheckerPiece {
  final CheckerSide side;
  final bool isKing;

  const CheckerPiece({required this.side, this.isKing = false});

  CheckerPiece crowned() => CheckerPiece(side: side, isKing: true);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CheckerPiece && other.side == side && other.isKing == isKing);

  @override
  int get hashCode => Object.hash(side, isKing);

  @override
  String toString() => '${side.label}${isKing ? ' king' : ''}';
}

/// Board size. Standard American checkers: 8x8, only the dark squares play.
const kBoardSize = 8;
const kSquareCount = kBoardSize * kBoardSize;

/// Men each side starts with.
const kMenPerSide = 12;

/// A cell is just `row * 8 + col`, the whole 64-square board flattened to one
/// list. Only the 32 squares where `(row + col)` is odd are ever occupied —
/// checkers is played on the dark diagonal, and this file uses that parity as
/// the definition of "dark" throughout. A flat index rather than a `(row,
/// col)` record because it is what travels in a [MovePiece] and what the wire
/// format needs to serialise: one small int instead of a pair.
int cellOf(int row, int col) => row * kBoardSize + col;

int rowOf(int cell) => cell ~/ kBoardSize;
int colOf(int cell) => cell % kBoardSize;

bool onBoard(int row, int col) =>
    row >= 0 && row < kBoardSize && col >= 0 && col < kBoardSize;

/// The dark squares — the only ones a piece may ever occupy or move to.
bool isDarkSquare(int row, int col) => (row + col).isOdd;

/// One jump a piece could make: hop over [over] and land on [to].
class CheckersJump {
  final int from;
  final int over;
  final int to;
  const CheckersJump({required this.from, required this.over, required this.to});
}

/// The board, whose turn it is, and — the one piece of extra bookkeeping a
/// multi-jump needs — which piece (if any) is mid-chain and must keep
/// capturing before the turn can pass.
///
/// Board storage: a flat `List<CheckerPiece?>` of 64 slots, indexed by
/// [cellOf]. The 32 light squares simply sit permanently `null`; wasting
/// half the list is a fair trade for never having to translate between a
/// "dark square index" and a "board index" anywhere else in this file.
class CheckersState {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, CheckerSide> sides;
  final List<CheckerPiece?> board;
  final int turnIndex;

  /// Set while a multi-jump chain is in progress: the cell the jumping piece
  /// is currently sitting on, which must jump again before the turn ends.
  /// Null the rest of the time, including at the start of every turn.
  final int? chainCell;

  final PlayerId? winnerId;

  const CheckersState({
    required this.playerOrder,
    required this.sides,
    required this.board,
    required this.turnIndex,
    this.chainCell,
    this.winnerId,
  });

  CheckersState copyWith({
    List<CheckerPiece?>? board,
    int? turnIndex,
    int? chainCell,
    bool clearChain = false,
    PlayerId? winnerId,
  }) => CheckersState(
    playerOrder: playerOrder,
    sides: sides,
    board: board ?? this.board,
    turnIndex: turnIndex ?? this.turnIndex,
    chainCell: clearChain ? null : (chainCell ?? this.chainCell),
    winnerId: winnerId ?? this.winnerId,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  bool get isFinished => winnerId != null;

  CheckerSide sideOf(PlayerId id) => sides[id]!;

  PlayerId playerOf(CheckerSide side) =>
      playerOrder.firstWhere((id) => sides[id] == side);

  CheckerPiece? pieceAt(int cell) => board[cell];

  /// All cells holding a piece of [side].
  Iterable<int> cellsOf(CheckerSide side) => [
    for (var c = 0; c < kSquareCount; c++)
      if (board[c]?.side == side) c,
  ];

  int pieceCountOf(CheckerSide side) => cellsOf(side).length;

  /// The four diagonal directions, as `(dRow, dCol)` pairs.
  static const _diagonals = [(-1, -1), (-1, 1), (1, -1), (1, 1)];

  /// Plain, non-capturing steps a piece on [cell] could take: one square
  /// diagonally forward onto an empty dark square (any diagonal direction
  /// for a king).
  List<int> simpleMovesFrom(int cell) {
    final piece = board[cell];
    if (piece == null) return const [];

    final row = rowOf(cell);
    final col = colOf(cell);
    final moves = <int>[];

    for (final (dr, dc) in _diagonals) {
      if (!piece.isKing && dr != piece.side.forwardRowDelta) continue;
      final r = row + dr;
      final c = col + dc;
      if (!onBoard(r, c)) continue;
      if (board[cellOf(r, c)] == null) moves.add(cellOf(r, c));
    }
    return moves;
  }

  /// Single jumps a piece on [cell] could make right now: hop an adjacent
  /// enemy piece into the empty square immediately beyond it. Multi-jump
  /// chains are just this, called again from the landing cell — see
  /// [CheckersEngine].
  List<CheckersJump> jumpsFrom(int cell) {
    final piece = board[cell];
    if (piece == null) return const [];

    final row = rowOf(cell);
    final col = colOf(cell);
    final jumps = <CheckersJump>[];

    for (final (dr, dc) in _diagonals) {
      if (!piece.isKing && dr != piece.side.forwardRowDelta) continue;
      final overRow = row + dr;
      final overCol = col + dc;
      final landRow = row + 2 * dr;
      final landCol = col + 2 * dc;
      if (!onBoard(landRow, landCol)) continue;

      final overPiece = board[cellOf(overRow, overCol)];
      if (overPiece == null || overPiece.side == piece.side) continue;
      if (board[cellOf(landRow, landCol)] != null) continue;

      jumps.add(
        CheckersJump(
          from: cell,
          over: cellOf(overRow, overCol),
          to: cellOf(landRow, landCol),
        ),
      );
    }
    return jumps;
  }

  /// Every jump [side] could open this turn with, across all its pieces.
  List<CheckersJump> allJumpsFor(CheckerSide side) => [
    for (final c in cellsOf(side)) ...jumpsFrom(c),
  ];

  /// American checkers' one non-negotiable rule: if a capture is on offer
  /// anywhere on the board, it must be taken. This is what that check looks
  /// like — the engine consults it before accepting a quiet step.
  bool mustCapture(CheckerSide side) => allJumpsFor(side).isNotEmpty;

  /// True once [side] has no piece able to move at all — the other loss
  /// condition alongside being wiped off the board.
  bool hasAnyMove(CheckerSide side) {
    for (final c in cellsOf(side)) {
      if (jumpsFrom(c).isNotEmpty || simpleMovesFrom(c).isNotEmpty) {
        return true;
      }
    }
    return false;
  }
}

/// Move a piece from one dark square to another. The engine works out on its
/// own whether that is a legal simple step or a legal jump — the move itself
/// carries no more than the two endpoints, same as a player pointing at a
/// square would.
sealed class CheckersMove {
  const CheckersMove();
}

final class MovePiece extends CheckersMove {
  final PlayerId playerId;
  final int fromCell;
  final int toCell;

  const MovePiece({
    required this.playerId,
    required this.fromCell,
    required this.toCell,
  });
}

/// What one player is allowed to know.
///
/// Same story as Ludo: a checkers board is face up, so the view carries the
/// whole position. The only things that differ between two players' views
/// are [yourTurn] and [legalOrigins] / [legalDestinationsFrom] — computed by
/// the engine so the board and the rules can't disagree about what's
/// tappable, and so a client can't invent a move the engine wouldn't accept.
class CheckersView {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, CheckerSide> sides;
  final List<CheckerPiece?> board;
  final PlayerId currentPlayer;
  final bool yourTurn;
  final CheckerSide yourSide;

  /// Every move the player on turn may make right now, keyed by the origin
  /// cell: which pieces are pickable, and where each may legally go. Already
  /// filtered by the engine for mandatory capture (only jumping pieces
  /// appear if a jump is on offer anywhere) and for an in-progress
  /// multi-jump (only the chained piece appears). Empty for the player not
  /// on turn.
  final Map<int, List<int>> legalMoves;

  final Map<PlayerId, int> pieceCounts;
  final PlayerId? winnerId;

  const CheckersView({
    required this.playerOrder,
    required this.sides,
    required this.board,
    required this.currentPlayer,
    required this.yourTurn,
    required this.yourSide,
    required this.legalMoves,
    required this.pieceCounts,
    this.winnerId,
  });
}
