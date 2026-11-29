// PURE DART. Chess rules and a small AI.
import 'dart:math';

import 'search.dart';

const pawn = 1, knight = 2, bishop = 3, rook = 4, queen = 5, king = 6;

class ChessMove {
  final int from, to;

  /// Piece a pawn becomes, or 0.
  final int promotion;
  const ChessMove(this.from, this.to, [this.promotion = 0]);

  @override
  String toString() => '$from-$to';
}

/// Square 0 is a8, square 63 is h1. White pieces are positive and move up the
/// board; black pieces are negative.
class ChessPosition {
  final List<int> board;

  /// 1 for white, -1 for black.
  final int turn;

  /// Squares of rooks and kings that have never moved.
  final Set<int> unmoved;

  /// The square a pawn may be captured onto en passant.
  final int? enPassant;

  /// Half moves since the last capture or pawn move.
  final int quietMoves;

  const ChessPosition(
    this.board,
    this.turn, {
    this.unmoved = const {},
    this.enPassant,
    this.quietMoves = 0,
  });

  factory ChessPosition.start() {
    const back = [rook, knight, bishop, queen, king, bishop, knight, rook];
    return ChessPosition(
      [
        for (final p in back) -p,
        ...List.filled(8, -pawn),
        ...List.filled(32, 0),
        ...List.filled(8, pawn),
        ...back,
      ],
      1,
      unmoved: const {0, 4, 7, 56, 60, 63},
    );
  }

  static const _straight = [(1, 0), (-1, 0), (0, 1), (0, -1)];
  static const _diagonal = [(1, 1), (1, -1), (-1, 1), (-1, -1)];
  static const _jumps = [
    (1, 2),
    (2, 1),
    (-1, 2),
    (-2, 1),
    (1, -2),
    (2, -1),
    (-1, -2),
    (-2, -1),
  ];

  static int _at(int row, int col) =>
      row < 0 || row > 7 || col < 0 || col > 7 ? -1 : row * 8 + col;

  bool isAttacked(int square, int by) {
    final row = square ~/ 8, col = square % 8;
    bool holds(int dr, int dc, int piece) {
      final s = _at(row + dr, col + dc);
      return s >= 0 && board[s] == piece * by;
    }

    // A pawn attacks forwards, so look one row behind it.
    if (holds(by, -1, pawn) || holds(by, 1, pawn)) return true;
    for (final (dr, dc) in _jumps) {
      if (holds(dr, dc, knight)) return true;
    }
    for (final (dr, dc) in [..._straight, ..._diagonal]) {
      if (holds(dr, dc, king)) return true;
      final slider = dr == 0 || dc == 0 ? rook : bishop;
      for (var n = 1; n < 8; n++) {
        final s = _at(row + dr * n, col + dc * n);
        if (s < 0) break;
        final p = board[s] * by;
        if (board[s] == 0) continue;
        if (p == slider || p == queen) return true;
        break;
      }
    }
    return false;
  }

  bool inCheck(int side) => isAttacked(board.indexOf(king * side), -side);

  List<ChessMove> _pseudoMoves() {
    final moves = <ChessMove>[];
    for (var from = 0; from < 64; from++) {
      if (board[from] * turn <= 0) continue;
      final piece = board[from].abs();
      final row = from ~/ 8, col = from % 8;

      if (piece == pawn) {
        void add(int to) {
          final last = to ~/ 8 == 0 || to ~/ 8 == 7;
          if (last) {
            for (final p in const [queen, rook, bishop, knight]) {
              moves.add(ChessMove(from, to, p));
            }
          } else {
            moves.add(ChessMove(from, to));
          }
        }

        final ahead = _at(row - turn, col);
        if (ahead >= 0 && board[ahead] == 0) {
          add(ahead);
          final home = turn == 1 ? 6 : 1;
          if (row == home) {
            final two = _at(row - 2 * turn, col);
            if (board[two] == 0) add(two);
          }
        }
        for (final dc in const [-1, 1]) {
          final to = _at(row - turn, col + dc);
          if (to >= 0 && (board[to] * turn < 0 || to == enPassant)) add(to);
        }
        continue;
      }

      final directions = switch (piece) {
        knight => _jumps,
        bishop => _diagonal,
        rook => _straight,
        _ => const [..._straight, ..._diagonal],
      };
      final slides = piece == bishop || piece == rook || piece == queen;
      for (final (dr, dc) in directions) {
        for (var n = 1; n < 8; n++) {
          final to = _at(row + dr * n, col + dc * n);
          if (to < 0 || board[to] * turn > 0) break;
          moves.add(ChessMove(from, to));
          if (!slides || board[to] != 0) break;
        }
      }

      if (piece == king && unmoved.contains(from) && !isAttacked(from, -turn)) {
        // King side, then queen side: the rook, the squares that must be
        // empty, and the square the king passes over.
        for (final (rookAt, empty, passing, to) in [
          (from + 3, [from + 1, from + 2], from + 1, from + 2),
          (from - 4, [from - 1, from - 2, from - 3], from - 1, from - 2),
        ]) {
          if (unmoved.contains(rookAt) &&
              board[rookAt] == rook * turn &&
              empty.every((s) => board[s] == 0) &&
              !isAttacked(passing, -turn)) {
            moves.add(ChessMove(from, to));
          }
        }
      }
    }
    return moves;
  }

  /// Applies [move] without checking that it is legal.
  ChessPosition apply(ChessMove move) {
    final next = [...board];
    final piece = next[move.from];
    final kind = piece.abs();
    var captured = next[move.to] != 0;

    if (kind == pawn && move.to == enPassant) {
      next[move.to + 8 * turn] = 0;
      captured = true;
    }
    next[move.to] = move.promotion != 0 ? move.promotion * turn : piece;
    next[move.from] = 0;
    if (kind == king && (move.to - move.from).abs() == 2) {
      final short = move.to > move.from;
      final rookFrom = short ? move.from + 3 : move.from - 4;
      final rookTo = short ? move.from + 1 : move.from - 1;
      next[rookTo] = next[rookFrom];
      next[rookFrom] = 0;
    }

    return ChessPosition(
      next,
      -turn,
      unmoved: {...unmoved}
        ..remove(move.from)
        ..remove(move.to),
      enPassant: kind == pawn && (move.to - move.from).abs() == 16
          ? (move.from + move.to) ~/ 2
          : null,
      quietMoves: captured || kind == pawn ? 0 : quietMoves + 1,
    );
  }

  List<ChessMove> legalMoves() => [
    for (final m in _pseudoMoves())
      if (!apply(m).inCheck(turn)) m,
  ];

  /// Identifies a position for the threefold repetition rule.
  String get repetitionKey =>
      '${board.join(",")}|$turn|${(unmoved.toList()..sort()).join(",")}'
      '|$enPassant';

  bool get isCheckmate => inCheck(turn) && legalMoves().isEmpty;

  /// Stalemate, fifty quiet moves each, or too little material to mate.
  bool get isDraw {
    if (quietMoves >= 100) return true;
    final others = board.where((p) => p != 0 && p.abs() != king).toList();
    if (others.isEmpty ||
        (others.length == 1 &&
            (others.first.abs() == knight || others.first.abs() == bishop))) {
      return true;
    }
    return !inCheck(turn) && legalMoves().isEmpty;
  }

  static const _values = [0, 100, 320, 330, 500, 900, 0];

  double _material(int side) {
    var total = 0.0;
    for (var s = 0; s < 64; s++) {
      final p = board[s];
      if (p == 0) continue;
      final row = s ~/ 8, col = s % 8;
      // Pieces are worth a little more near the middle, pawns as they advance.
      final centre = 7 - (row - 3.5).abs() - (col - 3.5).abs();
      final placement = switch (p.abs()) {
        pawn => (p > 0 ? 6 - row : row - 1) * 6 + centre,
        knight || bishop => centre * 6,
        queen => centre,
        _ => 0,
      };
      total += (_values[p.abs()] + placement) * (p.sign == side ? 1 : -1);
    }
    return total;
  }
}

ChessMove? chooseChessMove(
  ChessPosition position, {
  int depth = 3,
  Random? random,
}) {
  final ai = position.turn;
  return bestMove<ChessPosition, ChessMove>(
    state: position,
    depth: depth,
    // Captures first, which lets the search cut off far more of the tree.
    moves: (p) => p.quietMoves >= 100
        ? <ChessMove>[]
        : (p.legalMoves()..sort(
            (a, b) => p.board[b.to].abs().compareTo(p.board[a.to].abs()),
          )),
    apply: (p, m) => p.apply(m),
    aiToMove: (p) => p.turn == ai,
    score: (p) {
      if (p.legalMoves().isEmpty) {
        if (!p.inCheck(p.turn)) return 0;
        return p.turn == ai ? -kWinScore : kWinScore;
      }
      return p.quietMoves >= 100 ? 0 : p._material(ai);
    },
    random: random,
  );
}
