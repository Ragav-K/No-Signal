import 'package:flutter/material.dart';

import '../theme.dart';
import 'arcade/arcade_screen.dart';
import 'boards/board_screens.dart';
import 'boards/line_game.dart';
import 'dice/yahtzee_solo.dart';
import 'puzzles/puzzle_screens.dart';
import 'words/word_screens.dart';

class SoloGameScreen extends StatelessWidget {
  final String gameId;
  final String title;
  final Color accent;

  const SoloGameScreen({
    super.key,
    required this.gameId,
    required this.title,
    required this.accent,
  });

  Widget _game(Key key) => switch (gameId) {
    'sudoku' => SudokuGame(key: key, accent: accent),
    '2048' => Game2048(key: key, accent: accent),
    'minesweeper' => MinesweeperGame(key: key, accent: accent),
    'nonogram' => NonogramGame(key: key, accent: accent),
    'fifteen' => FifteenGame(key: key, accent: accent),
    'lights' => LightsGame(key: key, accent: accent),
    'flow' => FlowGame(key: key, accent: accent),
    'memory' => MemoryGame(key: key, accent: accent),
    'wordle' => WordleGame(key: key, accent: accent),
    'anagram' => AnagramGame(key: key, accent: accent),
    'hangman' => HangmanGame(key: key, accent: accent),
    'crossword' => CrosswordGame(key: key, accent: accent),
    'checkers' => CheckersSoloGame(key: key, accent: accent),
    'chess' => ChessSoloGame(key: key, accent: accent),
    'reversi' => ReversiSoloGame(key: key, accent: accent),
    'dots' => DotsSoloGame(key: key, accent: accent),
    'yahtzee' => YahtzeeSoloGame(key: key, accent: accent),
    'tic_tac_toe' ||
    'connect_four' => LineGame(key: key, id: gameId, accent: accent),
    _ => ArcadeScreen(key: key, id: gameId, accent: accent),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title.toUpperCase())),
    body: DecoratedBox(
      decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: _game(ValueKey(gameId)),
        ),
      ),
    ),
  );
}
