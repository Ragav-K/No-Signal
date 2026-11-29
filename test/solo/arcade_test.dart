import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/solo/arcade/arcade_logic.dart';
import 'package:no_signal/solo/solo_game_screen.dart';
import 'package:no_signal/theme.dart';

void _run(ArcadeGame game, double seconds) {
  for (var t = 0.0; t < seconds; t += 1 / 60) {
    game.update(1 / 60);
  }
}

void main() {
  test('snake grows when it eats and dies at the wall', () {
    final game = SnakeGame(Random(1))..food = (x: 8, y: 7);
    game.step();
    expect(game.body, hasLength(4));
    expect(game.score, 1);
    game.food = (x: 0, y: 0);
    for (var i = 0; i < 20; i++) {
      game.step();
    }
    expect(game.over, isTrue);
  });

  test('snake cannot reverse into itself', () {
    final game = SnakeGame(Random(1))..turn(-1, 0);
    game.step();
    expect(game.over, isFalse);
    expect(game.body.first, (x: 8, y: 7));
  });

  test('tetris clears a full row and drops the rest', () {
    final game = TetrisGame(Random(1));
    final bottom = TetrisGame.width * (TetrisGame.height - 1);
    game.cells.fillRange(bottom, game.cells.length, 1);
    game.cells[bottom - 1] = 2;
    game.clearLines();
    expect(game.lines, 1);
    expect(game.score, 100);
    expect(game.cells.last, 2);
  });

  test('tetris ends once the stack reaches the top', () {
    final game = TetrisGame(Random(1));
    for (var i = 0; i < 100 && !game.over; i++) {
      game.hardDrop();
    }
    expect(game.over, isTrue);
  });

  test('tapper and dino end if you never act', () {
    final tapper = TapperGame(Random(1));
    final dino = DinoGame(Random(1));
    _run(tapper, 5);
    _run(dino, 10);
    expect(tapper.over, isTrue);
    expect(dino.over, isTrue);
  });

  test('a jump clears the first cactus', () {
    final dino = DinoGame(Random(1));
    dino.cacti.add((x: 0.32, width: 0.04, height: 0.09));
    dino.jump();
    _run(dino, 0.6);
    expect(dino.over, isFalse);
  });

  test('breakout loses all three balls if the paddle stays away', () {
    final game = BreakoutGame(Random(1));
    for (var i = 0; i < 40000 && !game.over; i++) {
      game.serve();
      game.movePaddle(game.ball.x < 0.5 ? 1 : 0);
      game.update(1 / 60);
    }
    expect(game.over, isTrue);
    expect(game.lives, 0);
  });

  test('pong is played to the target score', () {
    final game = PongGame(Random(1));
    _run(game, 120);
    expect(game.over, isTrue);
    expect(max(game.score, game.aiScore), PongGame.target);
  });

  test('simon grows the pattern and ends on a wrong pad', () {
    final game = SimonGame(Random(1));
    _run(game, 3);
    expect(game.listening, isTrue);
    game.press(game.sequence.first);
    expect(game.score, 1);
    expect(game.sequence, hasLength(2));
    _run(game, 3);
    game.press((game.sequence.first + 1) % 4);
    expect(game.over, isTrue);
  });

  test('whack scores a hit and the round times out', () {
    final game = WhackGame(Random(1));
    _run(game, 0.5);
    final mole = game.moles.keys.first;
    game.bombs.clear();
    game.hit(mole);
    expect(game.score, 1);
    _run(game, 31);
    expect(game.over, isTrue);
  });

  // Every rebuilt game opens, draws and survives being played for a moment.
  for (final id in [
    'snake',
    'tetris',
    'tapper',
    'breakout',
    'dino',
    'pong',
    'whack',
    'simon',
    'checkers',
    'chess',
    'reversi',
    'dots',
    'tic_tac_toe',
    'connect_four',
  ]) {
    testWidgets('$id opens and plays on a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.sticker(),
          home: SoloGameScreen(gameId: id, title: id, accent: AppTheme.cyan),
        ),
      );
      final start = find.text('START');
      if (start.evaluate().isNotEmpty) {
        await tester.tap(start);
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }
      expect(tester.takeException(), isNull);
      // Closing mid-game must not leave a clock or a timer running.
      await tester.pumpWidget(const SizedBox());
    });
  }
}
