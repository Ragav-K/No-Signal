import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'tic_tac_toe_engine.dart';
import 'tic_tac_toe_screen.dart';

/// Tic-Tac-Toe's registration with the shell.
final ticTacToeModule = GameModule(
  id: 'tic_tac_toe',
  title: 'Tic-Tac-Toe',
  tagline: 'Three in a row wins. Classic, quick, no setup.',
  icon: Icons.grid_3x3,
  color: AppTheme.hueClassic,
  minPlayers: const TicTacToeEngine().minPlayers,
  maxPlayers: const TicTacToeEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => TicTacToeScreen(args: args),
);
