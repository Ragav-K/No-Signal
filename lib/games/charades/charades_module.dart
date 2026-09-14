import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'charades_engine.dart';
import 'charades_screen.dart';

final charadesModule = GameModule(
  id: 'charades',
  title: 'Charades',
  tagline: 'Phone on your forehead. Tilt down to score, up to pass.',
  icon: Icons.theater_comedy_outlined,
  color: AppTheme.hueTalking,
  minPlayers: const CharadesEngine().minPlayers,
  maxPlayers: const CharadesEngine().maxPlayers,
  usesCategories: true,
  usesDifficulty: true,
  build: (context, args) => CharadesScreen(args: args),
);
