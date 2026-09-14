import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'pictionary_engine.dart';
import 'pictionary_screen.dart';

final pictionaryModule = GameModule(
  id: 'pictionary',
  title: 'Pictionary',
  tagline: 'Draw it on the phone. Everyone else shouts.',
  icon: Icons.brush_outlined,
  color: AppTheme.hueTalking,
  minPlayers: const PictionaryEngine().minPlayers,
  maxPlayers: const PictionaryEngine().maxPlayers,
  usesCategories: true,
  usesDifficulty: true,
  build: (context, args) => PictionaryScreen(args: args),
);
