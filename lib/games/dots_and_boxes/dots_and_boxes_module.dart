import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'dots_and_boxes_engine.dart';
import 'dots_and_boxes_screen.dart';

/// Dots and Boxes's registration with the shell.
final dotsAndBoxesModule = GameModule(
  id: 'dots_and_boxes',
  title: 'Dots and Boxes',
  tagline: 'Draw a line, claim a box. Complete one and go again.',
  icon: Icons.grid_on,
  color: AppTheme.hueClassic,
  minPlayers: const DotsAndBoxesEngine().minPlayers,
  maxPlayers: const DotsAndBoxesEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => DotsAndBoxesScreen(args: args),
);
