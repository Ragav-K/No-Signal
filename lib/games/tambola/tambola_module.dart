import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'tambola_engine.dart';
import 'tambola_screen.dart';

final tambolaModule = GameModule(
  id: 'tambola',
  title: 'Tambola',
  tagline: 'A ticket each. Early five, the lines, then the full house.',
  icon: Icons.confirmation_number_outlined,
  color: AppTheme.hueBoard,
  minPlayers: const TambolaEngine().minPlayers,
  maxPlayers: const TambolaEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => TambolaScreen(args: args),
);
