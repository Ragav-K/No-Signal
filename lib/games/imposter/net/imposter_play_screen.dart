import 'package:flutter/material.dart';

import '../../../core/player.dart';
import '../../../shell/widgets/hold_to_reveal.dart';
import '../../../shell/widgets/round_scores.dart';
import '../../../shell/widgets/round_timer.dart';
import '../../../shell/widgets/turn_order_list.dart';
import '../../../shell/widgets/vote_panel.dart';
import '../imposter_state.dart';

/// Networked Imposter, from one player's seat.
///
/// **This widget is used unchanged by the host and by every client.** It is
/// handed an [ImposterView] and a callback, and it has no idea whether the
/// view was computed locally or arrived over Bluetooth, or whether the move it
/// emits will be applied directly or sent as a packet.
///
/// That is architecture rules #2 and #4 arriving at the same place: because
/// the host reads its own view through the same `viewFor` call, and submits
/// through the same `applyMove`, there is nothing left for a host-specific
/// screen to do differently.
///
/// It is a genuinely different screen from the pass-and-play one, though, and
/// that is correct rather than duplication: with a phone each, nobody passes
/// anything. There is no handover gate, no relay, and everybody votes at the
/// same time on their own device.
class ImposterPlayScreen extends StatelessWidget {
  final ImposterView view;

  /// Who this device is.
  final PlayerId me;

  /// Whether this device is running the room. Only the host gets the buttons
  /// that move everyone forward — otherwise five people race to end the
  /// discussion.
  final bool isHost;

  final String Function(PlayerId) nameOf;
  final List<Player> players;

  final void Function(ImposterMove move) onMove;

  /// Points to show at the end. The host computes these; a client is told.
  final Map<PlayerId, int> scores;

  /// Shown when the host bounces something, or the link hiccups.
  final String? notice;

  const ImposterPlayScreen({
    super.key,
    required this.view,
    required this.me,
    required this.isHost,
    required this.nameOf,
    required this.players,
    required this.onMove,
    this.scores = const {},
    this.notice,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Imposter'),
        actions: [
          if (isHost)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Center(child: Text('Host')),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (notice != null)
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.errorContainer,
                padding: const EdgeInsets.all(12),
                child: Text(
                  notice!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            Expanded(child: _buildPhase(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildPhase(BuildContext context) => switch (view.phase) {
    ImposterPhase.reveal => _buildReveal(context),
    ImposterPhase.describe => _buildDescribe(context),
    ImposterPhase.discuss => _buildDiscuss(context),
    ImposterPhase.vote => _buildVote(context),
    ImposterPhase.result => _buildResult(context),
  };

  // ---------------------------------------------------------------- reveal

  Widget _buildReveal(BuildContext context) {
    final theme = Theme.of(context);

    // Already looked — wait for the rest.
    if (view.youHaveRevealed) {
      return _Waiting(
        icon: Icons.hourglass_empty,
        title: 'Waiting for the others',
        detail:
            '${view.revealedCount} of ${view.totalPlayers} have seen '
            'their word.',
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Text(
            'Only you can see this word.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Center(
              child: HoldToReveal(
                hideFrom: HideFrom.everyoneElse,
                viewerName: nameOf(me),
                builder: (context) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Your word', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 16),
                    Text(
                      view.yourWord,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displaySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'One person here has a different word.',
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
            onPressed: () => onMove(MarkRevealed(me)),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------- describe

  Widget _buildDescribe(BuildContext context) {
    final theme = Theme.of(context);
    final names = view.clueOrder.map(nameOf).toList();
    final myTurn = view.clueOrder.indexOf(me);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Say your clue', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
            'Say one word about it, out loud, in this order. '
            'Do not say the word itself.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          TurnOrderList(names: names, activeIndex: 0),
          const SizedBox(height: 12),
          Center(
            child: Text(
              myTurn == 0 ? 'You go first' : 'You are number ${myTurn + 1}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 24),
          if (isHost)
            FilledButton(
              onPressed: () => onMove(const StartDiscussion()),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: const Text('Everyone has said a clue'),
            )
          else
            _HostControls(text: 'The host moves things on.'),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- discuss

  Widget _buildDiscuss(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const SizedBox(height: 8),
          Text('Talk it out', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Who was not clear?',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          // Each device runs its own clock. It does not have to be in sync —
          // it is a prompt for the room, not a rule the game enforces, and
          // syncing timers over Bluetooth would be real work for no benefit.
          const RoundTimer(duration: Duration(minutes: 2)),
          const Spacer(),
          if (isHost)
            FilledButton(
              onPressed: () => onMove(const StartVoting()),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: const Text('Vote now'),
            )
          else
            _HostControls(text: 'The host starts the vote.'),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ vote

  Widget _buildVote(BuildContext context) {
    if (view.youHaveVoted) {
      return _Waiting(
        icon: Icons.how_to_vote_outlined,
        title: 'Vote locked in',
        detail: '${view.votesCast} of ${view.totalPlayers} have voted.',
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: VotePanel(
        candidates: players,
        excluding: me,
        title: 'Who is the imposter?',
        onSubmit: (accusedId) =>
            onMove(CastVote(voterId: me, accusedId: accusedId)),
      ),
    );
  }

  // ---------------------------------------------------------------- result

  Widget _buildResult(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final imposter = nameOf(view.imposterId!);
    final caught = view.imposterCaught!;
    final votedOut = view.votedOut == null ? null : nameOf(view.votedOut!);
    final iWasImposter = view.imposterId == me;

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
                ? 'The vote was tied, so nobody went out.'
                : '$votedOut was voted out.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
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
              children: [
                _Row(
                  label: 'The imposter was',
                  value: iWasImposter ? '$imposter (you)' : imposter,
                ),
                _Row(label: 'Everyone had', value: view.realWord!),
                _Row(label: '$imposter had', value: view.decoyWord!),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Votes', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final e
              in (view.voteTally!.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value))))
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(child: Text(nameOf(e.key))),
                  Text('${e.value}'),
                ],
              ),
            ),
          const SizedBox(height: 20),
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(scores: scores, nameOf: nameOf),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(isHost ? 'Back to the room' : 'Leave'),
          ),
        ],
      ),
    );
  }
}

/// Shown while this player is ahead of the room.
class _Waiting extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;

  const _Waiting({
    required this.icon,
    required this.title,
    required this.detail,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.primary),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tells a client who is driving, so nobody hunts for a button they don't have.
class _HostControls extends StatelessWidget {
  final String text;
  const _HostControls({required this.text});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(
        Icons.lock_outline,
        size: 16,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 8),
      Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ],
  );
}

class _Row extends StatelessWidget {
  final String label;
  final String value;
  const _Row({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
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
