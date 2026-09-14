import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/hold_to_reveal.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_timer.dart';
import '../../shell/widgets/turn_order_list.dart';
import '../../shell/widgets/vote_panel.dart';
import 'imposter_controller.dart';
import 'imposter_state.dart';

/// Imposter, end to end: reveal -> describe -> discuss -> vote -> result.
///
/// Every branch below reads an [ImposterView] obtained from the controller.
/// The raw [ImposterState] is not reachable from this file — not by
/// convention, but because the controller doesn't expose it.
class ImposterScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const ImposterScreen({super.key, required this.args});

  @override
  State<ImposterScreen> createState() => _ImposterScreenState();
}

class _ImposterScreenState extends State<ImposterScreen> {
  late ImposterController _game;

  /// Whether the current player has actually held to reveal at least once,
  /// so "Done" can't be tapped past without looking.
  ///
  /// Handover state used to live here too; [PlayerRelay] owns it now.
  bool _hasPeeked = false;

  bool _scoresApplied = false;

  @override
  void initState() {
    super.initState();
    _game = ImposterController(
      setup: GameSetup(
        players: widget.args.players,
        seed: widget.args.seed,
        categoryId: widget.args.categoryId,
      ),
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

    // Fold the round's points into the session exactly once.
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Backing out mid-round would strand the group, so make it deliberate.
      canPop: _game.phase == ImposterPhase.result,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Imposter'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _game.phase == ImposterPhase.result
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(child: _buildPhase()),
      ),
    );
  }

  Widget _buildPhase() => switch (_game.phase) {
    ImposterPhase.reveal => _buildReveal(),
    ImposterPhase.describe => _buildDescribe(),
    ImposterPhase.discuss => _buildDiscuss(),
    ImposterPhase.vote => _buildVote(),
    ImposterPhase.result => _buildResult(),
  };

  // ---------------------------------------------------------------- reveal

  Widget _buildReveal() {
    final nextId = _game.nextToReveal;
    if (nextId == null) return const SizedBox.shrink();

    final player = _game.playerById(nextId);
    final view = _game.viewFor(nextId);

    return PlayerRelay(
      player: player,
      subtitle:
          '${view.revealedCount} of ${view.totalPlayers} have '
          'seen their word.',
      builder: (context, player) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              'Hold the phone flat. Nobody should see it.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Expanded(
              child: Center(
                child: HoldToReveal(
                  hideFrom: HideFrom.everyoneElse,
                  viewerName: player.name,
                  onRevealed: () => setState(() => _hasPeeked = true),
                  builder: (context) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Your word',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        view.yourWord,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 16),
                      // No player is ever told whether their word is the real
                      // one or the decoy. Working that out is the game.
                      Text(
                        'One person here has a different word.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _hasPeeked
                  ? () {
                      setState(() => _hasPeeked = false);
                      _game.submit(MarkRevealed(nextId));
                    }
                  : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: Text(
                _hasPeeked ? 'Got it — pass on' : 'Hold above to see',
              ),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------- describe

  Widget _buildDescribe() {
    // Any player's view carries the clue order — it's public information.
    final view = _game.viewFor(_game.players.first.id);
    final names = view.clueOrder
        .map((id) => _game.playerById(id).name)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Give your clues',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          Text(
            'Say one word about it, in this order. Do not say the word itself.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          TurnOrderList(names: names, activeIndex: 0),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => _game.submit(const StartDiscussion()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Everyone has said a clue'),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- discuss

  Widget _buildDiscuss() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const SizedBox(height: 8),
          Text('Discuss', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Talk it out. Who was not clear?',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          RoundTimer(
            duration: const Duration(minutes: 2),
            onComplete: () {
              // The timer running out is a prompt, not a rule — the group may
              // want another thirty seconds. So it doesn't force the phase.
            },
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => _game.submit(const StartVoting()),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Vote now'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ vote

  Widget _buildVote() {
    final voterId = _game.nextToVote;
    if (voterId == null) return const SizedBox.shrink();

    final voter = _game.playerById(voterId);
    final view = _game.viewFor(voterId);

    return PlayerRelay(
      player: voter,
      subtitle:
          '${view.votesCast} of ${view.totalPlayers} have voted. '
          'Votes stay secret until everyone is done.',
      builder: (context, voter) => Padding(
        padding: const EdgeInsets.all(20),
        child: VotePanel(
          candidates: _game.players,
          excluding: voter.id,
          title: 'Who is the imposter?',
          onSubmit: (accusedId) =>
              _game.submit(CastVote(voterId: voter.id, accusedId: accusedId)),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- result

  Widget _buildResult() {
    // Everyone sees the same thing now, so any viewer will do.
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final imposter = _game.playerById(view.imposterId!);
    final caught = view.imposterCaught!;
    final votedOut = view.votedOut == null
        ? null
        : _game.playerById(view.votedOut!);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Icon(
            caught ? Icons.verified_outlined : Icons.theater_comedy_outlined,
            size: 64,
            color: caught ? scheme.primary : scheme.error,
          ),
          const SizedBox(height: 16),
          Text(
            caught ? 'Imposter caught!' : 'The imposter got away',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            votedOut == null
                ? 'The vote was tied, so nobody was thrown out.'
                : '${votedOut.name} was voted out.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          _ResultCard(
            children: [
              _ResultRow(label: 'The imposter was', value: imposter.name),
              _ResultRow(label: 'Everyone had', value: view.realWord!),
              _ResultRow(label: '${imposter.name} had', value: view.decoyWord!),
            ],
          ),
          const SizedBox(height: 16),
          Text('Votes', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          _VoteTally(
            tally: view.voteTally!,
            nameOf: (id) => _game.playerById(id).name,
            imposterId: view.imposterId!,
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
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _playAgain,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Play again'),
          ),
        ],
      ),
    );
  }

  void _playAgain() {
    _game.removeListener(_onGameChanged);
    _game.dispose();
    setState(() {
      _scoresApplied = false;
      _hasPeeked = false;
      _game = ImposterController(
        setup: GameSetup(
          players: widget.args.players,
          // A fresh seed, or the same round would be dealt again.
          seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
          categoryId: widget.args.categoryId,
        ),
      );
      _game.addListener(_onGameChanged);
    });
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Abandon the round?'),
        content: const Text('Nobody gets points.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abandon'),
          ),
        ],
      ),
    );
    if (quit == true && mounted) Navigator.pop(context);
  }
}

class _ResultCard extends StatelessWidget {
  final List<Widget> children;
  const _ResultCard({required this.children});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(children: children),
  );
}

class _ResultRow extends StatelessWidget {
  final String label;
  final String value;
  const _ResultRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VoteTally extends StatelessWidget {
  final Map<PlayerId, int> tally;
  final String Function(PlayerId) nameOf;
  final PlayerId imposterId;

  const _VoteTally({
    required this.tally,
    required this.nameOf,
    required this.imposterId,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entries = tally.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      children: [
        for (final e in entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                if (e.key == imposterId)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.person_search,
                      size: 18,
                      color: scheme.primary,
                    ),
                  ),
                Expanded(
                  child: Text(
                    nameOf(e.key),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: e.key == imposterId
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
                Text('${e.value}', style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
      ],
    );
  }
}
