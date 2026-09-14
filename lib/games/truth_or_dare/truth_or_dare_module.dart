import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'truth_or_dare_engine.dart';
import 'truth_or_dare_screen.dart';

final truthOrDareModule = GameModule(
  id: 'truth_or_dare',
  title: 'Truth or Dare',
  tagline: 'The oldest one. Still works.',
  icon: Icons.local_fire_department_outlined,
  color: AppTheme.hueTalking,
  minPlayers: const TruthOrDareEngine().minPlayers,
  maxPlayers: const TruthOrDareEngine().maxPlayers,
  build: (context, args) => TruthOrDareScreen(args: args),
);
