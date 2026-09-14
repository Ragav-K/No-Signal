import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'yahtzee_engine.dart';
import 'yahtzee_screen.dart';

/// Yahtzee's registration with the shell.
final yahtzeeModule = GameModule(
  id: 'yahtzee',
  title: 'Yahtzee',
  tagline: 'Five dice, three rolls, thirteen boxes to fill.',
  icon: Icons.casino,
  color: AppTheme.hueBoard,
  minPlayers: const YahtzeeEngine().minPlayers,
  maxPlayers: const YahtzeeEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => YahtzeeScreen(args: args),
);
