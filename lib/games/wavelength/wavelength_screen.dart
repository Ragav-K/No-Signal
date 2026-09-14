import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/hold_to_reveal.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'wavelength_controller.dart';
import 'wavelength_state.dart';

/// Wavelength: clue -> guess together -> result.
class WavelengthScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const WavelengthScreen({super.key, required this.args});

  @override
  State<WavelengthScreen> createState() => _WavelengthScreenState();
}

class _WavelengthScreenState extends State<WavelengthScreen> {
  late WavelengthController _game;
  bool _hasPeeked = false;
  bool _scoresApplied = false;

  /// Where the dial currently sits. UI-only until the group commits.
  double _dial = 50;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  WavelengthController _newGame(int seed) {
    final game = WavelengthController(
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
    appBar: AppBar(title: const Text('Wavelength')),
    body: SafeArea(child: _buildPhase()),
  );

  Widget _buildPhase() => switch (_game.phase) {
    WavelengthPhase.clue => _buildClue(),
    WavelengthPhase.guessing => _buildGuessing(),
    WavelengthPhase.result => _buildResult(),
  };

  // ------------------------------------------------------------------ clue

  Widget _buildClue() {
    final giver = _game.playerById(_game.clueGiverId);
    final view = _game.viewFor(giver.id);

    return PlayerRelay(
      player: giver,
      subtitle: 'Only ${giver.name} sees where the target is.',
      builder: (context, giver) {
        final theme = Theme.of(context);

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              _SpectrumLabels(left: view.leftPole, right: view.rightPole),
              const SizedBox(height: 16),
              Expanded(
                child: Center(
                  child: HoldToReveal(
                    hideFrom: HideFrom.everyoneElse,
                    viewerName: giver.name,
                    onRevealed: () => setState(() => _hasPeeked = true),
                    builder: (context) => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('The target', style: theme.textTheme.labelLarge),
                        const SizedBox(height: 16),
                        _TargetBar(
                          target: view.target!,
                          left: view.leftPole,
                          right: view.rightPole,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Say one word that lands here. No numbers, no pointing.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _hasPeeked
                    ? () => _game.submit(const ClueGiven())
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: Text(
                  _hasPeeked
                      ? 'Clue given — hand it over'
                      : 'Hold above to see',
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // -------------------------------------------------------------- guessing

  Widget _buildGuessing() {
    // Rendered through a guesser's view, which genuinely has no target in it.
    // The phone sits face-up in the middle during this phase, so that matters.
    final view = _game.viewFor(_game.aGuesserId);
    final giver = _game.playerById(_game.clueGiverId);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            '${giver.name} gave the clue',
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Talk it out. Move the dial together.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          _SpectrumLabels(left: view.leftPole, right: view.rightPole),
          const SizedBox(height: 8),
          Slider(
            value: _dial,
            max: 100,
            divisions: 100,
            label: '${_dial.round()}',
            onChanged: (v) => setState(() => _dial = v),
          ),
          Text(
            '${_dial.round()}',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => _game.submit(SubmitGuess(_dial.round())),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Lock it in'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- result

  Widget _buildResult() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final band = view.band!;

    final headline = switch (band) {
      4 => 'Dead on',
      3 => 'Close',
      2 => 'Not bad',
      _ => 'Way off',
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Text(
            headline,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w900,
              color: band > 0 ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Target ${view.revealedTarget}, you said ${view.guess} — '
            '${view.distance} away.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          _SpectrumLabels(left: view.leftPole, right: view.rightPole),
          const SizedBox(height: 8),
          _TargetBar(
            target: view.revealedTarget!,
            guess: view.guess,
            left: view.leftPole,
            right: view.rightPole,
          ),
          const SizedBox(height: 24),
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: _game.roundScores,
            nameOf: (id) => _game.playerById(id).name,
            emptyLabel: 'Nothing this time — everyone gets zero together.',
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Back to games'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _playAgain,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Another round'),
          ),
        ],
      ),
    );
  }

  void _playAgain() {
    _game.removeListener(_onChanged);
    _game.dispose();
    setState(() {
      _scoresApplied = false;
      _hasPeeked = false;
      _dial = 50;
      _game = _newGame(DateTime.now().microsecondsSinceEpoch & 0x7fffffff);
    });
  }
}

class _SpectrumLabels extends StatelessWidget {
  final String left;
  final String right;

  const _SpectrumLabels({required this.left, required this.right});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: Text(left, style: style)),
        Flexible(
          child: Text(right, style: style, textAlign: TextAlign.right),
        ),
      ],
    );
  }
}

/// The line, with the target marked and optionally the group's guess.
class _TargetBar extends StatelessWidget {
  final int target;
  final int? guess;
  final String left;
  final String right;

  const _TargetBar({
    required this.target,
    required this.left,
    required this.right,
    this.guess,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // Keep the markers inside the bar at the extremes.
        double x(int value) => (value / 100 * width).clamp(6.0, width - 6);

        return SizedBox(
          height: 56,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 12,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: LinearGradient(
                    colors: [scheme.surfaceContainerHighest, scheme.primary],
                  ),
                ),
              ),
              Positioned(
                left: x(target) - 2,
                child: Container(
                  width: 4,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (guess != null)
                Positioned(
                  left: x(guess!) - 8,
                  child: Icon(
                    Icons.arrow_drop_down,
                    size: 32,
                    color: scheme.error,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
