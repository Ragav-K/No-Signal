import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'truth_or_dare_controller.dart';
import 'truth_or_dare_state.dart';

/// Truth or Dare: choose -> prompt -> resolve, round and round until someone
/// calls it.
///
/// No hold-to-reveal anywhere: nothing in this game is secret, so the phone
/// just sits in the middle and everybody reads it.
class TruthOrDareScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const TruthOrDareScreen({super.key, required this.args});

  @override
  State<TruthOrDareScreen> createState() => _TruthOrDareScreenState();
}

class _TruthOrDareScreenState extends State<TruthOrDareScreen> {
  late TruthOrDareController _game;
  bool _scoresApplied = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  TruthOrDareController _newGame(int seed) {
    final game = TruthOrDareController(
      setup: GameSetup(players: widget.args.players, seed: seed),
    );
    game.addListener(_onChanged);
    return game;
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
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

  @override
  Widget build(BuildContext context) {
    final finished = _game.phase == TruthOrDarePhase.result;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Truth or Dare'),
        actions: [
          if (!finished)
            TextButton(
              onPressed: () => _game.submit(const EndGame()),
              child: const Text('Finish'),
            ),
        ],
      ),
      body: SafeArea(child: _buildPhase()),
    );
  }

  Widget _buildPhase() => switch (_game.phase) {
    TruthOrDarePhase.choosing => _buildChoosing(),
    TruthOrDarePhase.prompt => _buildPrompt(),
    TruthOrDarePhase.result => _buildResult(),
  };

  Widget _buildChoosing() {
    final player = _game.playerById(_game.currentPlayer);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Spacer(),
          Text('It\'s', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            player.name,
            textAlign: TextAlign.center,
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 40),
          Row(
            children: [
              Expanded(
                child: _BigChoice(
                  label: 'Truth',
                  icon: Icons.chat_bubble_outline,
                  color: theme.colorScheme.primaryContainer,
                  onTap: () =>
                      _game.submit(const ChoosePrompt(PromptKind.truth)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _BigChoice(
                  label: 'Dare',
                  icon: Icons.local_fire_department_outlined,
                  color: theme.colorScheme.errorContainer,
                  onTap: () =>
                      _game.submit(const ChoosePrompt(PromptKind.dare)),
                ),
              ),
            ],
          ),
          const Spacer(),
        ],
      ),
    );
  }

  Widget _buildPrompt() {
    final view = _game.viewFor(_game.currentPlayer);
    final player = _game.playerById(view.currentPlayer);
    final isDare = view.currentKind == PromptKind.dare;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Center(
            child: Chip(
              label: Text(isDare ? 'DARE' : 'TRUTH'),
              backgroundColor: isDare
                  ? scheme.errorContainer
                  : scheme.primaryContainer,
            ),
          ),
          const Spacer(),
          Text(
            view.currentPrompt!,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(height: 1.35),
          ),
          const Spacer(),
          Text(
            'Did ${player.name} do it?',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _game.submit(const ResolvePrompt(completed: true)),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Done it'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () =>
                _game.submit(const ResolvePrompt(completed: false)),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Chickened out'),
          ),
        ],
      ),
    );
  }

  Widget _buildResult() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Text(
            'How it went',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
          for (final p in _game.players)
            ListTile(
              title: Text(p.name),
              subtitle: Text(
                '${view.truthsDone[p.id] ?? 0} truths · '
                '${view.daresDone[p.id] ?? 0} dares · '
                '${view.passed[p.id] ?? 0} chickened out',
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

class _BigChoice extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _BigChoice({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    borderRadius: BorderRadius.circular(20),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 140,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 32),
            const SizedBox(height: 10),
            Text(
              label,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    ),
  );
}
