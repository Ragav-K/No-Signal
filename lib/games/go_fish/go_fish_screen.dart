import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'go_fish_controller.dart';
import 'go_fish_state.dart';

/// Go Fish on one phone, passed around the table.
///
/// Same shape as UNO's screen: a [PlayerRelay] wrapped round a private table.
/// A hand here is only private while the right person is holding the phone,
/// so the handover gate is the entire privacy mechanism — the rest of the
/// screen just renders whatever [GoFishController.viewFor] hands it, which is
/// never more than what that one player is entitled to know.
class GoFishScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const GoFishScreen({super.key, required this.args});

  @override
  State<GoFishScreen> createState() => _GoFishScreenState();
}

class _GoFishScreenState extends State<GoFishScreen> {
  late GoFishController _game;
  bool _scoresApplied = false;
  String? _notice;

  GoFishRank? _selectedRank;
  PlayerId? _selectedTarget;

  @override
  void initState() {
    super.initState();
    _game = GoFishController(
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
    // A fresh turn (either a new player, or the same one going again) starts
    // with nothing picked.
    setState(() {
      _selectedRank = null;
      _selectedTarget = null;
    });
  }

  void _submit() {
    final rank = _selectedRank;
    final target = _selectedTarget;
    if (rank == null || target == null) return;

    final ok = _game.submit(
      AskForRank(
        playerId: _game.currentPlayer,
        targetPlayerId: target,
        rank: rank,
      ),
    );
    _notice = ok ? null : _game.lastRejection;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Go Fish'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _game.isFinished
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(child: _game.isFinished ? _buildResult() : _buildTurn()),
      ),
    );
  }

  Widget _buildTurn() {
    final current = _game.currentPlayer;
    final player = _game.playerById(current);
    final view = _game.viewFor(current);

    return PlayerRelay(
      player: player,
      subtitle:
          'You have ${view.yourHand.length} '
          '${view.yourHand.length == 1 ? "card" : "cards"}. '
          '${view.drawPileCount} left in the deck.',
      builder: (context, player) => _buildTable(view),
    );
  }

  Widget _buildTable(GoFishView view) {
    final theme = Theme.of(context);
    final others = view.playerOrder.where((id) => id != view.currentPlayer);

    // Distinct ranks in hand, with counts, for the picker.
    final counts = <GoFishRank, int>{};
    for (final c in view.yourHand) {
      counts[c.rank] = (counts[c.rank] ?? 0) + 1;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (view.lastResult != null) _buildResultBanner(view.lastResult!),
          if (_notice != null) ...[
            const SizedBox(height: 12),
            Text(
              _notice!,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          Text('Books', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _buildBooks(view),
          const SizedBox(height: 24),
          Text('Your hand', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final rank in GoFishRank.values)
                if (counts.containsKey(rank))
                  _RankChip(
                    label: '${rank.label} ×${counts[rank]}',
                    selected: _selectedRank == rank,
                    onTap: view.askableRanks.contains(rank)
                        ? () => setState(() => _selectedRank = rank)
                        : null,
                  ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Ask who?', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in others)
                _RankChip(
                  label:
                      '${_game.playerById(id).name} (${view.handCounts[id]})',
                  selected: _selectedTarget == id,
                  onTap: () => setState(() => _selectedTarget = id),
                ),
            ],
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _selectedRank != null && _selectedTarget != null
                ? _submit
                : null,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: Text(
              _selectedRank == null || _selectedTarget == null
                  ? 'Pick a rank and a player'
                  : 'Ask ${_game.playerById(_selectedTarget!).name} for a ${_selectedRank!.label}',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultBanner(GoFishAskResult result) {
    final theme = Theme.of(context);
    final askerName = _game.playerById(result.askerId).name;
    final targetName = _game.playerById(result.targetId).name;

    final String message;
    if (result.hit) {
      message =
          '$askerName got ${result.cardsTransferred} '
          '${result.rank.label}${result.cardsTransferred == 1 ? "" : "s"} '
          'from $targetName. Go again!';
    } else if (result.caughtOnFish) {
      message =
          '$targetName had none. Go fish — and $askerName drew exactly a '
          '${result.rank.label}! Go again!';
    } else {
      message = '$targetName had none. Go fish! Pass the phone.';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildBooks(GoFishView view) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final id in view.playerOrder)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '${_game.playerById(id).name}: '
              '${view.books[id]?.length ?? 0} '
              '${(view.books[id]?.length ?? 0) == 1 ? "book" : "books"}',
              style: theme.textTheme.bodyMedium,
            ),
          ),
      ],
    );
  }

  Widget _buildResult() {
    final winners = _game.winnerIds;
    final viewerId = winners.isNotEmpty ? winners.first : _game.currentPlayer;
    final view = _game.viewFor(viewerId);
    final theme = Theme.of(context);

    final title = winners.length > 1
        ? 'It\'s a tie!'
        : '${_game.playerById(winners.first).name} wins!';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          _buildBooks(view),
          const SizedBox(height: 24),
          RoundScores(
            scores: _game.roundScores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the round?'),
        content: const Text('The hands are lost and nobody scores.'),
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

class _RankChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _RankChip({required this.label, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: onTap == null ? null : (_) => onTap!(),
    );
  }
}
