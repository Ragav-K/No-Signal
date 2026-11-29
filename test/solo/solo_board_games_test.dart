import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/checkers/checkers_engine.dart';
import 'package:no_signal/games/dots_and_boxes/dots_and_boxes_engine.dart';
import 'package:no_signal/solo/boards/chess_logic.dart';
import 'package:no_signal/solo/boards/engine_ais.dart';
import 'package:no_signal/solo/boards/reversi_logic.dart';

const _setup = GameSetup(
  players: [
    Player(id: kYou, name: 'You'),
    Player(id: kAi, name: 'AI'),
  ],
  seed: 0,
);

/// Counts the leaf positions [depth] moves ahead.
int _perft(ChessPosition p, int depth) => depth == 0
    ? 1
    : p.legalMoves().fold(0, (sum, m) => sum + _perft(p.apply(m), depth - 1));

/// A position from rows written top (rank 8) to bottom.
ChessPosition _position(
  String rows, {
  int turn = 1,
  Set<int> unmoved = const {},
}) {
  const kinds = 'pnbrqk';
  return ChessPosition(
    [
      for (final ch in rows.replaceAll('/', '').split(''))
        ch == '.'
            ? 0
            : (kinds.indexOf(ch.toLowerCase()) + 1) *
                  (ch == ch.toUpperCase() ? 1 : -1),
    ],
    turn,
    unmoved: unmoved,
  );
}

void main() {
  group('chess', () {
    // Published move counts: any error in a rule shows up here.
    test('move counts from the start are correct', () {
      final start = ChessPosition.start();
      expect(_perft(start, 1), 20);
      expect(_perft(start, 2), 400);
      expect(_perft(start, 3), 8902);
    });

    test('castling, pins and promotion are counted correctly', () {
      // The widely used "Kiwipete" test position.
      final p = _position(
        'r...k..r/p.ppqpb./bn..pnp./...PN.../'
        '.p..P.../..N..Q.p/PPPBBPPP/R...K..R',
        unmoved: {0, 4, 7, 56, 60, 63},
      );
      expect(_perft(p, 1), 48);
      expect(_perft(p, 2), 2039);
    });

    test('en passant is counted correctly', () {
      final p = _position(
        '......../..p...../...p..../KP.....r/'
        '.R...p.k/......../....P.P./........',
      );
      expect(_perft(p, 1), 14);
      expect(_perft(p, 2), 191);
      expect(_perft(p, 3), 2812);
    });

    test('the AI finds a mate in one', () {
      final p = _position(
        '......k./.....ppp/......../......../'
        '......../......../......../R.....K.',
      );
      final move = chooseChessMove(p, random: Random(1))!;
      expect(p.apply(move).isCheckmate, isTrue);
    });
  });

  group('reversi', () {
    test('the opening has four moves and each flips one disc', () {
      final game = Reversi.start();
      expect(game.movesFor(1), hasLength(4));
      final next = game.apply(game.movesFor(1).first);
      expect(next.count(1), 4);
      expect(next.count(-1), 1);
    });

    test('two AIs always finish a game', () {
      var game = Reversi.start();
      var turns = 0;
      while (!game.isOver && turns++ < 80) {
        game = game.apply(chooseReversiMove(game, depth: 2)!);
      }
      expect(game.isOver, isTrue);
    });
  });

  test('the checkers AI plays only legal moves', () {
    var state = const CheckersEngine().createInitialState(_setup);
    for (var turn = 0; turn < 60 && !state.isFinished; turn++) {
      final move = chooseCheckersMove(state, depth: 2, random: Random(turn))!;
      final next = applyCheckers(state, move);
      expect(identical(next, state), isFalse);
      state = next;
    }
  });

  test('the dots AI takes a box on offer and finishes a game', () {
    var state = const DotsAndBoxesEngine().createInitialState(_setup);
    while (!state.isFinished) {
      final player = state.currentPlayer;
      final offered = dotsMoves(state).any(
        (m) =>
            applyDots(state, m).boxCountOf(player) > state.boxCountOf(player),
      );
      final next = applyDots(state, chooseDotsMove(state, random: Random(2))!);
      if (offered) {
        expect(next.boxCountOf(player), greaterThan(state.boxCountOf(player)));
      }
      state = next;
    }
    expect(state.boxOwners, hasLength(16));
  });
}
