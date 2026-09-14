import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/pass_phone.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/round_timer.dart';
import 'taboo_controller.dart';
import 'taboo_state.dart';

/// Taboo: pass-and-play, two teams, one clue-giver at a time against a clock.
///
/// The flow per turn is [PassPhoneGate] (confirm the right person is holding
/// the phone) -> a private reveal of the word and its taboo list with a
/// Start button -> the round timer, during which the clue-giver taps Got it!
/// or Skip -> [TimeExpired] hands the phone to the other team's next
/// clue-giver. This mirrors `charades_screen.dart`'s ready -> playing ->
/// result shape, with an extra private-reveal step in front of it because,
/// unlike Charades, the secret here cannot be protected by which way the
/// phone is held — it has to be protected by not showing it to the guessing
/// team at all.
class TabooScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const TabooScreen({super.key, required this.args});

  /// How long a clue-giver's turn lasts.
  static const kTurnSeconds = 60;

  @override
  State<TabooScreen> createState() => _TabooScreenState();
}

class _TabooScreenState extends State<TabooScreen> {
  late TabooController _game;
  bool _scoresApplied = false;

  /// True once the named clue-giver has confirmed they're holding the phone,
  /// for *this* turn only. Reset to false the moment a turn ends, so the next
  /// clue-giver gets their own pass-phone gate before seeing anything.
  bool _passed = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  TabooController _newGame(int seed) {
    final game = TabooController(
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

  void _startTurn() {
    _game.submit(const StartTurn());
  }

  void _markCorrect() {
    _game.submit(const MarkCorrect());
  }

  void _markSkip() {
    _game.submit(const MarkSkip());
  }

  void _timeUp() {
    _game.submit(const TimeExpired());
    setState(() => _passed = false);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _game.phase == TabooPhase.gameOver,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _confirmQuit();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Taboo'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _game.phase == TabooPhase.gameOver
              ? () => Navigator.pop(context)
              : _confirmQuit,
        ),
      ),
      body: SafeArea(child: _buildPhase()),
    ),
  );

  Widget _buildPhase() => switch (_game.phase) {
    TabooPhase.ready => _passed ? _buildReveal() : _buildPassPhone(),
    TabooPhase.active => _buildActive(),
    TabooPhase.gameOver => _buildResult(),
  };

  Widget _buildPassPhone() {
    final clueGiver = _game.playerById(_game.clueGiverId);
    final teamName = _game.currentTeam == TabooTeam.a ? 'Team A' : 'Team B';

    return PassPhoneGate(
      toPlayerName: clueGiver.name,
      subtitle: "$teamName's turn to guess. Everyone else, look away.",
      onReady: () => setState(() => _passed = true),
    );
  }

  Widget _buildReveal() {
    final view = _game.viewFor(_game.clueGiverId);
    final card = view.card!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Only you should be looking at this',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Describe',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            card.word,
            textAlign: TextAlign.center,
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            "Without saying",
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final taboo in card.tabooWords)
                Chip(label: Text(taboo)),
            ],
          ),
          const Spacer(),
          Text(
            '${TabooScreen.kTurnSeconds} seconds once you start.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _startTurn,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: const Text('Start'),
          ),
        ],
      ),
    );
  }

  Widget _buildActive() {
    final view = _game.viewFor(_game.clueGiverId);
    final card = view.card!;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildScoreboard(),
          const SizedBox(height: 12),
          RoundTimer(
            duration: const Duration(seconds: TabooScreen.kTurnSeconds),
            onComplete: _timeUp,
            showControls: false,
          ),
          const SizedBox(height: 20),
          Text(
            card.word,
            textAlign: TextAlign.center,
            style: theme.textTheme.displayMedium?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final taboo in card.tabooWords)
                Chip(label: Text(taboo)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${view.correctThisTurn} got · ${view.skippedThisTurn} skipped',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _markSkip,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  child: const Text('Skip'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _markCorrect,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                  ),
                  child: const Text('Got it!'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScoreboard() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final aTurn = _game.currentTeam == TabooTeam.a;

    Widget teamScore(String label, int score, bool active) => Column(
      children: [
        Text(
          label,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: active ? FontWeight.w800 : FontWeight.w500,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
        Text(
          '$score',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: active ? scheme.primary : null,
          ),
        ),
      ],
    );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        teamScore('Team A', _game.scoreA, aTurn),
        teamScore('Team B', _game.scoreB, !aTurn),
      ],
    );
  }

  Widget _buildResult() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final winnerName = view.winner == TabooTeam.a ? 'Team A' : 'Team B';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Text(
            '$winnerName wins!',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Team A ${view.scoreA} — Team B ${view.scoreB}',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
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
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End the game?'),
        content: const Text('The game ends now. Nobody gets points.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End it'),
          ),
        ],
      ),
    );
    if (quit == true && mounted) Navigator.pop(context);
  }
}
