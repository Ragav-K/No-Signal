import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'werewolf_engine.dart';
import 'werewolf_screen.dart';

final werewolfModule = GameModule(
  id: 'werewolf',
  title: 'Werewolf',
  tagline: 'The phone narrates. The village argues. Somebody is lying.',
  icon: Icons.dark_mode_outlined,
  color: AppTheme.hueSecrets,
  minPlayers: const WerewolfEngine().minPlayers,
  maxPlayers: const WerewolfEngine().maxPlayers,
  build: (context, args) => WerewolfScreen(args: args),
);
