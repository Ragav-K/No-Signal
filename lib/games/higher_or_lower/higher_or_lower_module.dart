import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'higher_or_lower_engine.dart';
import 'higher_or_lower_screen.dart';

/// Higher or Lower's registration with the shell.
final higherOrLowerModule = GameModule(
  id: 'higher_or_lower',
  title: 'Higher or Lower',
  tagline: 'One deck, one card at a time. Guess where it goes next.',
  icon: Icons.style,
  color: AppTheme.hueCards,
  minPlayers: const HigherOrLowerEngine().minPlayers,
  maxPlayers: const HigherOrLowerEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => HigherOrLowerScreen(args: args),
);
