import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'crazy_eights_engine.dart';
import 'crazy_eights_screen.dart';

/// Crazy Eights' registration with the shell.
///
/// Architecture rule #5: adding this game touched no other game — this file
/// plus one line in the registry is the entire integration.
final crazyEightsModule = GameModule(
  id: 'crazy_eights',
  title: 'Crazy Eights',
  tagline: 'Match the suit or the rank. Eights are wild.',
  icon: Icons.style,
  color: AppTheme.hueCards,
  minPlayers: const CrazyEightsEngine().minPlayers,
  maxPlayers: const CrazyEightsEngine().maxPlayers,
  // No word bank, so nothing to choose. The cards are the content.
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => CrazyEightsScreen(args: args),
);
