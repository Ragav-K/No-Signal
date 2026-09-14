import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'never_have_i_ever_engine.dart';
import 'never_have_i_ever_screen.dart';

final neverHaveIEverModule = GameModule(
  id: 'never_have_i_ever',
  title: 'Never Have I Ever',
  tagline: 'Ten fingers. Find out who has lived.',
  icon: Icons.back_hand_outlined,
  color: AppTheme.hueTalking,
  minPlayers: const NeverHaveIEverEngine().minPlayers,
  maxPlayers: const NeverHaveIEverEngine().maxPlayers,
  build: (context, args) => NeverHaveIEverScreen(args: args),
);
