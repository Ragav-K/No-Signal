import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'battleship_engine.dart';
import 'battleship_screen.dart';

final battleshipModule = GameModule(
  id: 'battleship',
  title: 'Battleship',
  tagline: 'Hidden fleets, pass the phone to place and fire in secret.',
  icon: Icons.directions_boat_filled_outlined,
  color: AppTheme.hueClassic,
  minPlayers: const BattleshipEngine().minPlayers,
  maxPlayers: const BattleshipEngine().maxPlayers,
  // Battleship has no word/category bank and no meaningful difficulty knob —
  // the challenge is entirely tactical, not content-driven.
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => BattleshipScreen(args: args),
);
