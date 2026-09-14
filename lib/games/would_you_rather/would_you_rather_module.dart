import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'would_you_rather_engine.dart';
import 'would_you_rather_screen.dart';

final wouldYouRatherModule = GameModule(
  id: 'would_you_rather',
  title: 'Would You Rather',
  tagline: 'Pick a side. Find out who agrees with you.',
  icon: Icons.compare_arrows,
  color: AppTheme.hueTalking,
  minPlayers: const WouldYouRatherEngine().minPlayers,
  maxPlayers: const WouldYouRatherEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => WouldYouRatherScreen(args: args),
);
