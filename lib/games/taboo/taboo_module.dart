import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'taboo_engine.dart';
import 'taboo_screen.dart';

final tabooModule = GameModule(
  id: 'taboo',
  title: 'Taboo',
  tagline: "Describe the word. Don't say the words you can't say.",
  icon: Icons.block,
  color: AppTheme.hueTalking,
  minPlayers: const TabooEngine().minPlayers,
  maxPlayers: const TabooEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => TabooScreen(args: args),
);
