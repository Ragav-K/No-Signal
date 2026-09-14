import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'connect_four_engine.dart';
import 'connect_four_screen.dart';

/// Connect Four's registration with the shell.
final connectFourModule = GameModule(
  id: 'connect_four',
  title: 'Connect Four',
  tagline: 'Drop your discs. Four in a row — any direction — wins.',
  icon: Icons.grid_view,
  color: AppTheme.hueClassic,
  minPlayers: const ConnectFourEngine().minPlayers,
  maxPlayers: const ConnectFourEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => ConnectFourScreen(args: args),
);
