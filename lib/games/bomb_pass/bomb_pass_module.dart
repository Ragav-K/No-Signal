import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'bomb_pass_engine.dart';
import 'bomb_pass_screen.dart';

final bombPassModule = GameModule(
  id: 'bomb_pass',
  title: 'Bomb pass',
  tagline: 'Name one, pass it on. Don\'t be holding it.',
  icon: Icons.local_fire_department_outlined,
  color: AppTheme.hueTalking,
  minPlayers: const BombPassEngine().minPlayers,
  maxPlayers: const BombPassEngine().maxPlayers,
  build: (context, args) => BombPassScreen(args: args),
);
