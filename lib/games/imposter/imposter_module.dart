import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'imposter_engine.dart';
import 'imposter_screen.dart';

/// Imposter's registration with the shell.
///
/// The whole game reaches the rest of the app through this one value. Note the
/// player limits come from the engine rather than being retyped here — the
/// rules live in exactly one place.
final imposterModule = GameModule(
  id: 'imposter',
  title: 'Imposter',
  tagline: 'Everyone gets a word. One of you got a different one.',
  icon: Icons.person_search_outlined,
  color: AppTheme.hueSecrets,
  minPlayers: const ImposterEngine().minPlayers,
  maxPlayers: const ImposterEngine().maxPlayers,
  usesCategories: true,
  // Step 6 gave the pairs a closeness rating, so the dial now means
  // something: hard deals near-synonyms the imposter can hide behind.
  usesDifficulty: true,
  build: (context, args) => ImposterScreen(args: args),
);
