import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'scattergories_engine.dart';
import 'scattergories_screen.dart';

final scattergoriesModule = GameModule(
  id: 'scattergories',
  title: 'Scattergories',
  tagline: 'One letter, five categories. Match nobody, score the point.',
  icon: Icons.edit_note,
  color: AppTheme.hueTalking,
  minPlayers: const ScattergoriesEngine().minPlayers,
  maxPlayers: const ScattergoriesEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => ScattergoriesScreen(args: args),
);
