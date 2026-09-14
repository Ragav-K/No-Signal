import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'checkers_engine.dart';
import 'checkers_screen.dart';

/// Checkers' registration with the shell.
final checkersModule = GameModule(
  id: 'checkers',
  title: 'Checkers',
  tagline: 'Jump your way across the board. Captures are mandatory.',
  icon: Icons.circle,
  color: AppTheme.hueClassic,
  minPlayers: const CheckersEngine().minPlayers,
  maxPlayers: const CheckersEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => CheckersScreen(args: args),
);
