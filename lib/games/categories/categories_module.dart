import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'categories_engine.dart';
import 'categories_screen.dart';

final categoriesModule = GameModule(
  id: 'categories',
  title: 'Categories',
  tagline: 'One letter, five prompts, two minutes. Pen and paper needed.',
  icon: Icons.abc,
  color: AppTheme.hueTalking,
  minPlayers: const CategoriesEngine().minPlayers,
  maxPlayers: const CategoriesEngine().maxPlayers,
  build: (context, args) => CategoriesScreen(args: args),
);
