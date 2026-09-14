import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'carrom_screen.dart';

/// Carrom's registration with the shell.
///
/// Unlike every other game in this app, Carrom is not a pure turn/state
/// engine — it is a real 2D physics simulation (friction, elastic collisions,
/// pockets). That breaks the "same state, same move, same result" contract
/// the rest of the games hold to, on purpose: a striker flick has no sane
/// discrete representation. See `carrom_screen.dart` for where that trade-off
/// lives and why it's contained to one file instead of leaking into the
/// shell.
final carromModule = GameModule(
  id: 'carrom',
  title: 'Carrom',
  tagline: 'Flick the striker. Pot your coins, then the queen.',
  icon: Icons.album_outlined,
  color: AppTheme.hueBoard,
  minPlayers: 2,
  maxPlayers: 4,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => CarromScreen(args: args),
);
