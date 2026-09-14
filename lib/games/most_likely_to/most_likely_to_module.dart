import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'most_likely_to_engine.dart';
import 'most_likely_to_screen.dart';

final mostLikelyToModule = GameModule(
  id: 'most_likely_to',
  title: 'Most Likely To',
  tagline: 'Point at who fits. No secrets, no mercy.',
  icon: Icons.emoji_people,
  color: AppTheme.hueTalking,
  minPlayers: const MostLikelyToEngine().minPlayers,
  maxPlayers: const MostLikelyToEngine().maxPlayers,
  build: (context, args) => MostLikelyToScreen(args: args),
);
