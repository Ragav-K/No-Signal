import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'blackjack_engine.dart';
import 'blackjack_screen.dart';

/// Blackjack's registration with the shell.
///
/// The no-stakes / points version — see `blackjack_engine.dart` for why: no
/// chips, no money, just round points against a rules-based dealer.
final blackjackModule = GameModule(
  id: 'blackjack',
  title: 'Blackjack',
  tagline: 'Beat the dealer, no-stakes — round points, not chips.',
  icon: Icons.style,
  color: AppTheme.hueCards,
  minPlayers: const BlackjackEngine().minPlayers,
  maxPlayers: const BlackjackEngine().maxPlayers,
  usesCategories: false,
  usesDifficulty: false,
  build: (context, args) => BlackjackScreen(args: args),
);
