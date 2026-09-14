import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'two_truths_and_a_lie_engine.dart';
import 'two_truths_and_a_lie_screen.dart';

/// Two Truths and a Lie's registration with the shell.
///
/// The whole game reaches the rest of the app through this one value. The
/// player limits come from the engine rather than being retyped here — the
/// rules live in exactly one place.
final twoTruthsAndALieModule = GameModule(
  id: 'two_truths_and_a_lie',
  title: 'Two Truths and a Lie',
  tagline: 'Two are real. One is not. Everyone else has to guess which.',
  icon: Icons.visibility_off_outlined,
  color: AppTheme.hueSecrets,
  minPlayers: const TwoTruthsAndALieEngine().minPlayers,
  maxPlayers: const TwoTruthsAndALieEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => TwoTruthsAndALieScreen(args: args),
);
