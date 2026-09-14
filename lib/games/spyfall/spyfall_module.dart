import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'spyfall_engine.dart';
import 'spyfall_screen.dart';

final spyfallModule = GameModule(
  id: 'spyfall',
  title: 'Spyfall',
  tagline: 'Everyone knows where they are. One of you has no idea.',
  icon: Icons.travel_explore_outlined,
  color: AppTheme.hueSecrets,
  minPlayers: const SpyfallEngine().minPlayers,
  maxPlayers: const SpyfallEngine().maxPlayers,
  // Spyfall draws from its own location bank rather than the shared word
  // categories, so the picker would be a lie. Step 6 may add location packs.
  usesCategories: false,
  build: (context, args) => SpyfallScreen(args: args),
);
