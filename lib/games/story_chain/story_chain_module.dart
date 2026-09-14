import 'package:flutter/material.dart';

import '../../shell/game_module.dart';
import '../../theme.dart';
import 'story_chain_engine.dart';
import 'story_chain_screen.dart';

final storyChainModule = GameModule(
  id: 'story_chain',
  title: 'Story chain',
  tagline: 'Write one sentence. See only the last one.',
  icon: Icons.auto_stories_outlined,
  color: AppTheme.hueTalking,
  minPlayers: const StoryChainEngine().minPlayers,
  maxPlayers: const StoryChainEngine().maxPlayers,
  build: (context, args) => StoryChainScreen(args: args),
);
