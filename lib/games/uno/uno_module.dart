import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'uno_engine.dart';
import 'uno_screen.dart';

/// UNO's registration with the shell.
///
/// Game #14, and adding it touched no other game — which is the whole of
/// architecture rule #5, tested by the fact that this file plus one line in
/// the registry is the entire integration.
final unoModule = GameModule(
  id: 'uno',
  title: 'UNO',
  tagline: 'Match the colour or the number. Last card, say it.',
  icon: Icons.style_outlined,
  color: AppTheme.hueCards,
  minPlayers: const UnoEngine().minPlayers,
  maxPlayers: const UnoEngine().maxPlayers,
  // No word bank, so nothing to choose. The cards are the content.
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => UnoScreen(args: args),
);
