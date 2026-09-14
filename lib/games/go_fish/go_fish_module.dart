import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'go_fish_engine.dart';
import 'go_fish_screen.dart';

/// Go Fish's registration with the shell.
///
/// One file plus one line in the registry, per architecture rule #5 — no
/// other game's files are touched by adding this one.
final goFishModule = GameModule(
  id: 'go_fish',
  title: 'Go Fish',
  tagline: 'Ask for a rank. Sink or swim, then go again.',
  icon: Icons.set_meal,
  color: AppTheme.hueCards,
  minPlayers: const GoFishEngine().minPlayers,
  maxPlayers: const GoFishEngine().maxPlayers,
  // The deck is the content — nothing to choose.
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => GoFishScreen(args: args),
);
