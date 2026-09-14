import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'snakes_engine.dart';
import 'snakes_screen.dart';

final snakesModule = GameModule(
  id: 'snakes',
  title: 'Snakes and Ladders',
  tagline: 'Throw, climb, slide. Land on a hundred exactly.',
  icon: Icons.stairs_outlined,
  color: AppTheme.hueBoard,
  minPlayers: const SnakesEngine().minPlayers,
  maxPlayers: const SnakesEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => SnakesScreen(args: args),
);
