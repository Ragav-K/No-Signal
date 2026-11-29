// PURE DART. AI opponents that play through the party games' own engines.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../games/checkers/checkers_engine.dart';
import '../../games/checkers/checkers_state.dart';
import '../../games/dots_and_boxes/dots_and_boxes_engine.dart';
import '../../games/dots_and_boxes/dots_and_boxes_state.dart';
import 'search.dart';

const kYou = 'you';
const kAi = 'ai';

const _checkers = CheckersEngine();

List<MovePiece> checkersMoves(CheckersState state) {
  if (state.isFinished) return [];
  final player = state.currentPlayer;
  final view = _checkers.viewFor(state, player);
  return [
    for (final entry in view.legalMoves.entries)
      for (final to in entry.value)
        MovePiece(playerId: player, fromCell: entry.key, toCell: to),
  ];
}

CheckersState applyCheckers(CheckersState state, MovePiece move) =>
    switch (_checkers.applyMove(state, move)) {
      MoveAccepted(state: final next) => next,
      MoveRejected() => state,
    };

MovePiece? chooseCheckersMove(
  CheckersState state, {
  int depth = 6,
  Random? random,
}) => bestMove<CheckersState, MovePiece>(
  state: state,
  depth: depth,
  moves: checkersMoves,
  apply: applyCheckers,
  aiToMove: (s) => s.currentPlayer == kAi,
  score: (s) {
    if (s.winnerId != null) {
      return s.winnerId == kAi ? kWinScore : -kWinScore;
    }
    var total = 0.0;
    for (var cell = 0; cell < kSquareCount; cell++) {
      final piece = s.pieceAt(cell);
      if (piece == null) continue;
      final advance = piece.side.forwardRowDelta == 1
          ? rowOf(cell)
          : 7 - rowOf(cell);
      final value = piece.isKing ? 175.0 : 100.0 + advance * 4;
      total += piece.side == s.sideOf(kAi) ? value : -value;
    }
    return total;
  },
  random: random,
);

const _dots = DotsAndBoxesEngine();

List<DotsAndBoxesMove> dotsMoves(DotsAndBoxesState state) => [
  for (var r = 0; r < kDots; r++)
    for (var c = 0; c < kBoxesPerSide; c++)
      if (!state.hEdgeDrawn(HEdge(r, c)))
        DrawHEdge(playerId: state.currentPlayer, edge: HEdge(r, c)),
  for (var r = 0; r < kBoxesPerSide; r++)
    for (var c = 0; c < kDots; c++)
      if (!state.vEdgeDrawn(VEdge(r, c)))
        DrawVEdge(playerId: state.currentPlayer, edge: VEdge(r, c)),
];

DotsAndBoxesState applyDots(DotsAndBoxesState state, DotsAndBoxesMove move) =>
    switch (_dots.applyMove(state, move)) {
      MoveAccepted(state: final next) => next,
      MoveRejected() => state,
    };

/// How many boxes the player now on turn could sweep up straight away.
int _takeable(DotsAndBoxesState state) {
  var current = state;
  final player = current.currentPlayer;
  var taken = 0;
  var found = true;
  while (found && !current.isFinished) {
    found = false;
    for (final move in dotsMoves(current)) {
      final next = applyDots(current, move);
      final gain = next.boxCountOf(player) - current.boxCountOf(player);
      if (gain > 0) {
        taken += gain;
        current = next;
        found = true;
        break;
      }
    }
  }
  return taken;
}

/// Takes any box on offer, otherwise draws a line that gives nothing away,
/// and when forced to give something away gives as little as possible.
DotsAndBoxesMove? chooseDotsMove(DotsAndBoxesState state, {Random? random}) {
  final moves = dotsMoves(state)..shuffle(random);
  if (moves.isEmpty) return null;
  final player = state.currentPlayer;
  DotsAndBoxesMove? choice;
  var cheapest = 1 << 30;
  for (final move in moves) {
    final next = applyDots(state, move);
    if (next.boxCountOf(player) > state.boxCountOf(player)) return move;
    final cost = _takeable(next);
    if (cost < cheapest) {
      cheapest = cost;
      choice = move;
    }
  }
  return choice;
}
