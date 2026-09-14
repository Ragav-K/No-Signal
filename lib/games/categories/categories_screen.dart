import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/round_timer.dart';
import 'categories_controller.dart';
import 'categories_state.dart';

/// Categories: write -> read out and score -> result.
///
/// Everyone needs pen and paper for this one; the phone holds the letter, the
/// prompts and the clock. That's a deliberate limit — five text fields per
/// player passed round a circle would take longer than the round itself.
class CategoriesScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const CategoriesScreen({super.key, required this.args});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late CategoriesController _game;
  bool _scoresApplied = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  CategoriesController _newGame(int seed) {
    final game = CategoriesController(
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Categories')),
    body: SafeArea(child: _buildPhase()),
  );

  Widget _buildPhase() => switch (_game.phase) {
    CategoriesPhase.writing => _buildWriting(),
    CategoriesPhase.scoring => _buildScoring(),
    CategoriesPhase.result => _buildResult(),
  };

  Widget _buildWriting() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 110,
              height: 110,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Text(
                view.letter,
                style: theme.textTheme.displayLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Every answer starts with this letter',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          for (var i = 0; i < view.categories.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${i + 1}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        view.categories[i],
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          Center(
            child: RoundTimer(
              duration: const Duration(minutes: 2),
              onComplete: () {
                // A prompt, not a rule — the group may want ten more seconds.
              },
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => _game.submit(const StartScoring()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Pens down — read them out'),
          ),
        ],
      ),
    );
  }

  Widget _buildScoring() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text(
            'Read your answers out. Tap how many the group allows.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              for (final p in _game.players)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.name, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 6),
                      SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: [
                          for (var n = 0; n <= view.categoryCount; n++)
                            ButtonSegment(value: n, label: Text('$n')),
                        ],
                        selected: {view.accepted[p.id] ?? -1},
                        emptySelectionAllowed: true,
                        onSelectionChanged: (sel) => _game.submit(
                          RecordScore(playerId: p.id, accepted: sel.first),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: FilledButton(
            onPressed: view.everyoneScored
                ? () => _game.submit(const FinishRound())
                : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              view.everyoneScored ? 'Finish the round' : 'Score everyone first',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResult() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final winners = view.winners!
        .map((id) => _game.playerById(id).name)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Icon(
            Icons.emoji_events_outlined,
            size: 56,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            winners.isEmpty || view.accepted.values.every((v) => v == 0)
                ? 'Nobody got anything'
                : '${winners.join(' and ')} took the round',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Letter ${view.letter}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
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
