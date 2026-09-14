import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'twenty_questions_engine.dart';
import 'twenty_questions_screen.dart';

final twentyQuestionsModule = GameModule(
  id: 'twenty_questions',
  title: '20 Questions',
  tagline: 'One person knows. Everyone else races to work it out.',
  icon: Icons.quiz_outlined,
  color: AppTheme.hueTalking,
  minPlayers: const TwentyQuestionsEngine().minPlayers,
  maxPlayers: const TwentyQuestionsEngine().maxPlayers,
  usesCategories: true,
  usesDifficulty: true,
  build: (context, args) => TwentyQuestionsScreen(args: args),
);
