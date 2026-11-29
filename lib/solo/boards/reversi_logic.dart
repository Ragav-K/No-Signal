// PURE DART. Reversi rules and AI.
import 'dart:math';

import 'search.dart';

/// An 8x8 board holding 1, -1 or 0.
class Reversi {
  final List<int> board;
  final int turn;
  const Reversi(this.board, this.turn);

  factory Reversi.start() {
    final board = List.filled(64, 0);
    board[27] = board[36] = -1;
    board[28] = board[35] = 1;
    return Reversi(board, 1);
  }

  /// The discs that playing [square] would turn over.
  List<int> flips(int square, [int? side]) {
    side ??= turn;
    if (board[square] != 0) return const [];
    final result = <int>[];
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        if (dr == 0 && dc == 0) continue;
        final run = <int>[];
        var r = square ~/ 8 + dr, c = square % 8 + dc;
        while (r >= 0 && r < 8 && c >= 0 && c < 8) {
          final s = r * 8 + c;
          if (board[s] != -side) {
            if (board[s] == side) result.addAll(run);
            break;
          }
          run.add(s);
          r += dr;
          c += dc;
        }
      }
    }
    return result;
  }

  List<int> movesFor(int side) => [
    for (var s = 0; s < 64; s++)
      if (flips(s, side).isNotEmpty) s,
  ];

  /// Plays [square]. The turn stays put if the opponent has no reply.
  Reversi apply(int square) {
    final next = [...board];
    for (final s in [square, ...flips(square)]) {
      next[s] = turn;
    }
    final moved = Reversi(next, -turn);
    return moved.movesFor(-turn).isEmpty ? Reversi(next, turn) : moved;
  }

  bool get isOver => movesFor(1).isEmpty && movesFor(-1).isEmpty;

  int count(int side) => board.where((v) => v == side).length;
}

double _evaluate(Reversi game, int ai) {
  if (game.isOver) {
    final lead = game.count(ai) - game.count(-ai);
    return lead == 0 ? 0 : lead.sign * kWinScore + lead;
  }
  var total = 0.0;
  for (var s = 0; s < 64; s++) {
    final owner = game.board[s];
    if (owner == 0) continue;
    final r = s ~/ 8, c = s % 8;
    final edgeR = r == 0 || r == 7, edgeC = c == 0 || c == 7;
    final corner = (r < 4 ? 0 : 7) * 8 + (c < 4 ? 0 : 7);
    // Corners can never be lost; squares beside an empty corner give it away.
    final besideCorner =
        s != corner &&
        (r - corner ~/ 8).abs() <= 1 &&
        (c - corner % 8).abs() <= 1;
    final weight = edgeR && edgeC
        ? 100.0
        : besideCorner && game.board[corner] == 0
        ? -25.0
        : edgeR || edgeC
        ? 8.0
        : 1.0;
    total += weight * (owner == ai ? 1 : -1);
  }
  // Having more choices than the opponent matters more than disc count.
  return total + 5 * (game.movesFor(ai).length - game.movesFor(-ai).length);
}

int? chooseReversiMove(Reversi game, {int depth = 4, Random? random}) {
  final ai = game.turn;
  return bestMove<Reversi, int>(
    state: game,
    depth: depth,
    moves: (g) => g.movesFor(g.turn),
    apply: (g, m) => g.apply(m),
    aiToMove: (g) => g.turn == ai,
    score: (g) => _evaluate(g, ai),
    random: random,
  );
}
