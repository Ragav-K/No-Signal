import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'wavelength_engine.dart';
import 'wavelength_screen.dart';

final wavelengthModule = GameModule(
  id: 'wavelength',
  title: 'Wavelength',
  tagline: 'One clue, one dial. The only game you all win together.',
  icon: Icons.tune,
  color: AppTheme.hueTalking,
  minPlayers: const WavelengthEngine().minPlayers,
  maxPlayers: const WavelengthEngine().maxPlayers,
  build: (context, args) => WavelengthScreen(args: args),
);
