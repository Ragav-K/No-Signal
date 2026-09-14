import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'rummy_engine.dart';
import 'rummy_screen.dart';

/// Rummy's registration with the shell.
///
/// Game #15. Same two lines of integration as every game before it.
final rummyModule = GameModule(
  id: 'rummy',
  title: 'Rummy',
  tagline: 'Thirteen cards. Two runs, one of them clean.',
  icon: Icons.dashboard_customize_outlined,
  color: AppTheme.hueCards,
  minPlayers: const RummyEngine().minPlayers,
  maxPlayers: const RummyEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => RummyScreen(args: args),
);
