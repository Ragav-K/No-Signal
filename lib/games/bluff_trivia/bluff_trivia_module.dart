import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'bluff_trivia_engine.dart';
import 'bluff_trivia_screen.dart';

/// Bluff Trivia's registration with the shell.
///
/// The whole game reaches the rest of the app through this one value. Note
/// the player limits come from the engine rather than being retyped here —
/// the rules live in exactly one place.
final bluffTriviaModule = GameModule(
  id: 'bluff_trivia',
  title: 'Bluff Trivia',
  tagline: 'Nobody knows the real answer. Convince them yours is it.',
  icon: Icons.lightbulb_outline,
  color: AppTheme.hueTalking,
  minPlayers: const BluffTriviaEngine().minPlayers,
  maxPlayers: const BluffTriviaEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => BluffTriviaScreen(args: args),
);
