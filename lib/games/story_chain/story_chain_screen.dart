import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'story_chain_controller.dart';
import 'story_chain_state.dart';

/// Story chain: write -> pass -> write, then read the whole thing aloud.
class StoryChainScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const StoryChainScreen({super.key, required this.args});

  @override
  State<StoryChainScreen> createState() => _StoryChainScreenState();
}

class _StoryChainScreenState extends State<StoryChainScreen> {
  late StoryChainController _game;
  final _textController = TextEditingController();
  bool _scoresApplied = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  StoryChainController _newGame(int seed) {
    final game = StoryChainController(
      setup: GameSetup(players: widget.args.players, seed: seed),
    );
    game.addListener(_onChanged);
    return game;
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  void _submitLine() {
    final ok = _game.submit(AddLine(_textController.text));
    if (ok) {
      _textController.clear();
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_game.lastRejection ?? 'Try again')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final revealing = _game.phase == StoryChainPhase.reveal;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Story chain'),
        actions: [
          if (!revealing)
            TextButton(
              onPressed: () => _game.submit(const FinishEarly()),
              child: const Text('End story'),
            ),
        ],
      ),
      body: SafeArea(child: revealing ? _buildReveal() : _buildWriting()),
    );
  }

  Widget _buildWriting() {
    final writer = _game.playerById(_game.currentWriter);
    final view = _game.viewFor(writer.id);

    return PlayerRelay(
      player: writer,
      subtitle:
          '${view.linesWritten} of ${view.targetLines} sentences written. '
          'You will only see the last one.',
      builder: (context, writer) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                view.linesWritten == 0
                    ? 'The story opens'
                    : 'The sentence before yours',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                // One line. Everything before it is in the engine's state and
                // is deliberately not in this view — that ignorance is the game.
                child: Text(
                  view.previousLine,
                  style: theme.textTheme.titleMedium?.copyWith(height: 1.4),
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _textController,
                autofocus: true,
                maxLines: 3,
                maxLength: StoryChainController.maxLineLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Your sentence',
                  border: OutlineInputBorder(),
                  helperText: 'Add one sentence. Nobody sees it until the end.',
                ),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _submitLine,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: Text(
                  view.linesRemaining <= 1
                      ? 'Finish the story'
                      : 'Done — pass on',
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReveal() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Text(
            'Read it out',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  view.starter!,
                  style: theme.textTheme.titleMedium?.copyWith(
                    height: 1.5,
                    fontStyle: FontStyle.italic,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                for (final line in view.fullStory!) ...[
                  Text(
                    line.text,
                    style: theme.textTheme.titleMedium?.copyWith(height: 1.5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _game.playerById(line.authorId).name,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: _game.roundScores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Back to games'),
          ),
        ],
      ),
    );
  }
}
