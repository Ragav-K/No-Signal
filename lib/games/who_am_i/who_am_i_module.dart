import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'who_am_i_engine.dart';
import 'who_am_i_screen.dart';

final whoAmIModule = GameModule(
  id: 'who_am_i',
  title: 'Who Am I?',
  tagline: 'One person guesses. Everyone else already knows.',
  icon: Icons.psychology_outlined,
  color: AppTheme.hueSecrets,
  minPlayers: const WhoAmIEngine().minPlayers,
  maxPlayers: const WhoAmIEngine().maxPlayers,
  usesCategories: true,
  // The first game where difficulty is a real dial rather than decoration.
  usesDifficulty: true,
  build: (context, args) => WhoAmIScreen(args: args),
);
