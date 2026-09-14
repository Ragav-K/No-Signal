import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'higher_or_lower_controller.dart';
import 'higher_or_lower_state.dart' hide Card;
import 'higher_or_lower_state.dart' as game show Card;

/// Higher or Lower on one phone.
///
/// No handover gate: there is nothing to hide from the group. Every revealed
/// card and every outcome is public the moment it happens — the only secret
/// in this game is the *next* card in the deck, and that stays behind the
/// engine, never handed to the UI at all. The phone sits in the middle of the
/// table and whoever's turn it is reaches for it, same spirit as Ludo.
class HigherOrLowerScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const HigherOrLowerScreen({super.key, required this.args});

  @override
  State<HigherOrLowerScreen> createState() => _HigherOrLowerScreenState();
}

class _HigherOrLowerScreenState extends State<HigherOrLowerScreen> {
  late HigherOrLowerController _game;
  bool _scoresApplied = false;

  @override
  void initState() {
    super.initState();
    _game = HigherOrLowerController(
      setup: GameSetup(players: widget.args.players, seed: widget.args.seed),
    );
    _game.addListener(_onGameChanged);
  }

  @override
  void dispose() {
    _game.removeListener(_onGameChanged);
    _game.dispose();
    super.dispose();
  }

  void _onGameChanged() {
    if (!mounted) return;
    if (_game.isFinished && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  void _guess(Guess guess) {
    _game.submit(
      GuessHigherOrLower(playerId: _game.currentPlayer, guess: guess),
    );
  }

  @override
  Widget build(BuildContext context) {
    final view = _game.viewFor(_game.currentPlayer);

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Higher or Lower'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _game.isFinished
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(
          child: _game.isFinished
              ? _ResultsView(
                  scores: _game.roundScores,
                  nameOf: (id) => _game.playerById(id).name,
                  onDone: () => Navigator.pop(context),
                )
              : _TableView(
                  view: view,
                  nameOf: (id) => _game.playerById(id).name,
                  onGuess: _guess,
                ),
        ),
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the game?'),
        content: const Text('The deck is lost and nobody scores.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }
}

class _TableView extends StatelessWidget {
  final HigherOrLowerView view;
  final String Function(String) nameOf;
  final void Function(Guess) onGuess;

  const _TableView({
    required this.view,
    required this.nameOf,
    required this.onGuess,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        children: [
          _Scoreboard(scores: view.correctGuesses, nameOf: nameOf),
          const SizedBox(height: 12),
          Text(
            '${view.cardsRemaining} card${view.cardsRemaining == 1 ? '' : 's'} left',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          if (view.lastGuessCorrect != null && view.lastRevealedCard != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                view.lastGuessCorrect!
                    ? 'Correct!'
                    : 'Wrong — it was ${view.lastRevealedCard!.rankLabel}${view.lastRevealedCard!.suit.symbol}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: view.lastGuessCorrect!
                      ? Colors.greenAccent
                      : theme.colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          _PlayingCard(card: view.currentCard),
          const SizedBox(height: 28),
          Text(
            "${nameOf(view.currentPlayer)}'s turn",
            style: theme.textTheme.titleMedium,
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: _GuessButton(
                  label: 'Lower',
                  icon: Icons.arrow_downward,
                  onPressed: () => onGuess(Guess.lower),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _GuessButton(
                  label: 'Higher',
                  icon: Icons.arrow_upward,
                  onPressed: () => onGuess(Guess.higher),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GuessButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  const _GuessButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(64)),
    );
  }
}

class _PlayingCard extends StatelessWidget {
  final game.Card card;

  const _PlayingCard({required this.card});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colour = card.suit.isRed ? Colors.redAccent : theme.colorScheme.onSurface;

    return Container(
      width: 160,
      height: 224,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            card.rankLabel,
            style: theme.textTheme.displayMedium?.copyWith(
              color: colour,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            card.suit.symbol,
            style: theme.textTheme.displaySmall?.copyWith(color: colour),
          ),
        ],
      ),
    );
  }
}

class _Scoreboard extends StatelessWidget {
  final Map<String, int> scores;
  final String Function(String) nameOf;

  const _Scoreboard({required this.scores, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Wrap(
      spacing: 12,
      runSpacing: 6,
      alignment: WrapAlignment.center,
      children: [
        for (final e in entries)
          Chip(
            label: Text('${nameOf(e.key)}: ${e.value}'),
            backgroundColor: theme.colorScheme.surfaceContainerHigh,
          ),
      ],
    );
  }
}

class _ResultsView extends StatelessWidget {
  final Map<String, int> scores;
  final String Function(String) nameOf;
  final VoidCallback onDone;

  const _ResultsView({
    required this.scores,
    required this.nameOf,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Deck\'s out', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 20),
            RoundScores(scores: scores, nameOf: nameOf),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onDone,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}
