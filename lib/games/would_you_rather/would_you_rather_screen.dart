import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'would_you_rather_controller.dart';
import 'would_you_rather_engine.dart';
import 'would_you_rather_state.dart';

/// Would You Rather: prompt -> everyone taps A or B -> split reveal -> next.
///
/// Public and face-up, like Never Have I Ever — a would-you-rather question
/// only works as a shared conversation starter, so there is no handover gate
/// and every player sees the identical view. Voting is one shared tally
/// screen rather than a pass-the-phone loop: the whole table taps A or B at
/// roughly the same moment (out loud, arguing about it, the way the game is
/// actually played), and the phone just needs to remember who tapped which
/// side before the split is revealed. Passing the phone player-by-player
/// would turn a noisy simultaneous vote into a slow queue and let later
/// voters be swayed by earlier ones — exactly the failure mode Never Have I
/// Ever's `RecordConfessions` pattern avoids.
class WouldYouRatherScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const WouldYouRatherScreen({super.key, required this.args});

  @override
  State<WouldYouRatherScreen> createState() => _WouldYouRatherScreenState();
}

class _WouldYouRatherScreenState extends State<WouldYouRatherScreen> {
  late WouldYouRatherController _game;
  bool _scoresApplied = false;

  /// Who has tapped A vs B for the prompt currently on screen. UI-only — the
  /// engine hears about it once, when the group is done voting.
  final Map<PlayerId, bool> _picks = {};

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  WouldYouRatherController _newGame(int seed) {
    final game = WouldYouRatherController(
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

  void _submitVotes() {
    final choices = {..._picks};
    setState(_picks.clear);
    _game.submit(RecordVotes(choices));
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Quit this game?'),
        content: const Text('Progress in this round will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quit'),
          ),
        ],
      ),
    );
    if (quit == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final finished = _game.phase == WouldYouRatherPhase.gameOver;

    return PopScope(
      canPop: finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Would You Rather'),
          actions: [
            if (!finished)
              TextButton(
                onPressed: () => _game.submit(const EndGame()),
                child: const Text('Finish'),
              ),
          ],
        ),
        body: SafeArea(child: finished ? _buildFinal() : _buildRound()),
      ),
    );
  }

  Widget _buildRound() {
    final view = _game.viewFor(_game.players.first.id);
    switch (view.phase) {
      case WouldYouRatherPhase.voting:
        return _buildVoting(view);
      case WouldYouRatherPhase.result:
        return _buildResult(view);
      case WouldYouRatherPhase.gameOver:
        return _buildFinal();
    }
  }

  Widget _buildVoting(WouldYouRatherView view) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Round ${view.round} of ${view.roundLimit}',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Would you rather…',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          _OptionCard(
            label: 'A',
            text: view.currentPrompt.optionA,
            color: scheme.primaryContainer,
          ),
          const SizedBox(height: 8),
          Text('or', textAlign: TextAlign.center, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _OptionCard(
            label: 'B',
            text: view.currentPrompt.optionB,
            color: scheme.secondaryContainer,
          ),
          const SizedBox(height: 20),
          Text('Tap each player\'s pick', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                for (final p in _game.players)
                  _PlayerPickTile(
                    name: p.name,
                    pick: _picks[p.id],
                    onPickA: () => setState(() => _picks[p.id] = true),
                    onPickB: () => setState(() => _picks[p.id] = false),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _submitVotes,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: Text(
              _picks.length == _game.players.length
                  ? 'Reveal the split'
                  : 'Reveal (${_picks.length}/${_game.players.length} voted)',
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () {
              setState(_picks.clear);
              _game.submit(const SkipPrompt());
            },
            child: const Text('Skip this one'),
          ),
        ],
      ),
    );
  }

  Widget _buildResult(WouldYouRatherView view) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final countA = view.countA ?? 0;
    final countB = view.countB ?? 0;
    final total = countA + countB;
    final fractionA = total == 0 ? 0.5 : countA / total;
    final majority = view.majority ?? const [];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Round ${view.round} of ${view.roundLimit}',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '$countA chose A, $countB chose B',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 24,
              child: Row(
                children: [
                  Expanded(
                    flex: (fractionA * 100).round().clamp(0, 100),
                    child: Container(color: scheme.primary),
                  ),
                  Expanded(
                    flex: (100 - (fractionA * 100).round()).clamp(0, 100),
                    child: Container(color: scheme.secondary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (majority.isEmpty)
            Text(
              'Dead even — nobody scores this round.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            )
          else
            Text(
              '${majority.map((id) => _game.playerById(id).name).join(', ')} '
              '${majority.length == 1 ? 'was' : 'were'} in the majority '
              '(+${WouldYouRatherEngine.kMajorityPoint})',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          const SizedBox(height: 20),
          Text('Scoreboard so far', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: view.scores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => _game.submit(const NextPrompt()),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: const Text('Next prompt'),
          ),
        ],
      ),
    );
  }

  Widget _buildFinal() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Icon(Icons.compare_arrows, size: 56, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text(
            'That\'s a wrap',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 24),
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: view.scores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  final String label;
  final String text;
  final Color color;

  const _OptionCard({required this.label, required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          CircleAvatar(radius: 16, child: Text(label)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: theme.textTheme.titleMedium?.copyWith(height: 1.3)),
          ),
        ],
      ),
    );
  }
}

class _PlayerPickTile extends StatelessWidget {
  final String name;
  final bool? pick;
  final VoidCallback onPickA;
  final VoidCallback onPickB;

  const _PlayerPickTile({
    required this.name,
    required this.pick,
    required this.onPickA,
    required this.onPickB,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(child: Text(name, style: theme.textTheme.titleMedium)),
              _PickButton(label: 'A', selected: pick == true, onTap: onPickA),
              const SizedBox(width: 8),
              _PickButton(label: 'B', selected: pick == false, onTap: onPickB),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PickButton({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? scheme.primary : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
