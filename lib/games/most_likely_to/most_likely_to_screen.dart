import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'most_likely_to_controller.dart';
import 'most_likely_to_state.dart';

/// Most Likely To: prompt -> everyone votes who fits it -> tally reveal -> next.
///
/// Public and face-up, like Never Have I Ever and Would You Rather — pointing
/// at someone is the entire game, so there is no handover gate and every
/// player sees the identical view.
///
/// Voting is walked one player at a time on the shared device rather than a
/// single "everyone taps the winner together" tap, because unlike Would You
/// Rather's two-option A/B split, this game is "which *name*", and letting
/// the group's first loud guess anchor everyone else's tap would flatten a
/// game about individual judgement into a copy of whoever answers first.
/// Walking the group ("does p0 vote — who does p0 think fits?") keeps each
/// person's pick their own, while it's still one on-screen device. The engine
/// itself never sees a mid-vote state — [RecordVotes] carries the whole
/// finished ballot at once, the same simultaneous-move shape Never Have I
/// Ever's `RecordConfessions` and Would You Rather's `RecordVotes` use.
class MostLikelyToScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const MostLikelyToScreen({super.key, required this.args});

  @override
  State<MostLikelyToScreen> createState() => _MostLikelyToScreenState();
}

class _MostLikelyToScreenState extends State<MostLikelyToScreen> {
  late MostLikelyToController _game;
  bool _scoresApplied = false;

  /// Whose turn it is to cast a vote, walking [_game.players] in order.
  int _voterIndex = 0;

  /// Votes cast so far for the prompt on screen. UI-only — the engine hears
  /// about it once, when everyone has voted.
  final Map<PlayerId, PlayerId> _votes = {};

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  MostLikelyToController _newGame(int seed) {
    final game = MostLikelyToController(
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

  void _resetBallot() {
    _voterIndex = 0;
    _votes.clear();
  }

  void _castVote(PlayerId votedFor) {
    final voter = _game.players[_voterIndex];
    setState(() {
      _votes[voter.id] = votedFor;
      _voterIndex++;
    });
    if (_voterIndex >= _game.players.length) {
      final ballot = {..._votes};
      setState(_resetBallot);
      _game.submit(RecordVotes(ballot));
    }
  }

  Future<void> _confirmQuit() async {
    final result = await showDialog<bool>(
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
    if (result == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final finished = _game.phase == MostLikelyToPhase.gameOver;

    return PopScope(
      canPop: finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Most Likely To'),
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
      case MostLikelyToPhase.voting:
        return _buildVoting(view);
      case MostLikelyToPhase.roundResult:
        return _buildResult(view);
      case MostLikelyToPhase.gameOver:
        return _buildFinal();
    }
  }

  Widget _buildVoting(MostLikelyToView view) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final voter = _game.players[_voterIndex];

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Round ${view.roundNumber} of ${view.roundLimit}',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Text(
                  'Most likely to…',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  view.currentPrompt ?? '',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            "${voter.name}'s turn — who do they vote for?",
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Vote ${_voterIndex + 1} of ${_game.players.length}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 2.4,
              children: [
                for (final p in _game.players)
                  if (p.id != voter.id)
                    _VoteTile(name: p.name, onTap: () => _castVote(p.id)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () {
              setState(_resetBallot);
              _game.submit(const SkipPrompt());
            },
            child: const Text('Skip this one'),
          ),
        ],
      ),
    );
  }

  Widget _buildResult(MostLikelyToView view) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final counts = view.lastVoteCounts ?? const {};
    final winners = view.lastWinners ?? const [];
    final maxCount = counts.values.fold(0, (a, b) => b > a ? b : a);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Round ${view.roundNumber} of ${view.roundLimit}',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            winners.isEmpty
                ? 'Nobody got a single vote'
                : '${winners.map((id) => _game.playerById(id).name).join(', ')} '
                      '${winners.length == 1 ? 'wins' : 'win'} this round',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 20),
          for (final p in _game.players)
            _VoteBar(
              name: p.name,
              count: counts[p.id] ?? 0,
              maxCount: maxCount == 0 ? 1 : maxCount,
              highlighted: winners.contains(p.id),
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
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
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
          Icon(Icons.emoji_people, size: 56, color: theme.colorScheme.primary),
          const SizedBox(height: 16),
          Text(
            'Votes are in',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 24),
          Text('Final scores', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: view.scores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 28),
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
}

class _VoteTile extends StatelessWidget {
  final String name;
  final VoidCallback onTap;

  const _VoteTile({required this.name, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Center(
          child: Text(
            name,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

class _VoteBar extends StatelessWidget {
  final String name;
  final int count;
  final int maxCount;
  final bool highlighted;

  const _VoteBar({
    required this.name,
    required this.count,
    required this.maxCount,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fraction = count / maxCount;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: highlighted ? FontWeight.w800 : FontWeight.w400,
                  ),
                ),
              ),
              Text('$count', style: theme.textTheme.bodyLarge),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: fraction.clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: scheme.surfaceContainerHighest,
              color: highlighted ? scheme.primary : scheme.secondary,
            ),
          ),
        ],
      ),
    );
  }
}
