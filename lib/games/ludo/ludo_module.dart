import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'ludo_engine.dart';
import 'ludo_screen.dart';

/// Ludo's registration with the shell.
final ludoModule = GameModule(
  id: 'ludo',
  title: 'Ludo',
  tagline: 'Four tokens each. Six to come out, exact count to get home.',
  icon: Icons.casino_outlined,
  color: AppTheme.hueBoard,
  minPlayers: const LudoEngine().minPlayers,
  maxPlayers: const LudoEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => LudoScreen(args: args),
);
