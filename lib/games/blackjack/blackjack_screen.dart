import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'blackjack_controller.dart';
import 'blackjack_state.dart';

/// Blackjack on one phone.
///
/// No handover gate, same reasoning as [LudoScreen]: a Blackjack table is
/// semi-public. Every player's hand is normally dealt face up for the whole
/// table to see — that's how the game is actually played, pass-and-play or
/// not — so there is no player secret here to hide from anybody else. The
/// only card that is ever hidden is the dealer's hole card, and it is hidden
/// from *everyone* equally, the same way for whoever is holding the phone at
/// any moment. A handover gate exists to stop the person holding the phone
/// from seeing something that belongs to somebody else; nothing here belongs
/// to anybody but the table as a whole, so the gate has nothing to protect.
/// The phone just sits in the middle and whoever's turn it is reaches for it,
/// exactly like Ludo.
class BlackjackScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const BlackjackScreen({super.key, required this.args});

  @override
  State<BlackjackScreen> createState() => _BlackjackScreenState();
}

class _BlackjackScreenState extends State<BlackjackScreen> {
  late BlackjackController _game;
  bool _scoresApplied = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _game = BlackjackController(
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

  void _submit(BlackjackMove move) {
    final ok = _game.submit(move);
    _notice = ok ? null : _game.lastRejection;
  }

  @override
  Widget build(BuildContext context) {
    // Any player's view is the same public information, since nothing here
    // is secret to any one of them — see the class doc. 'p0' is as good a
    // seat as any to render from.
    final view = _game.viewFor(_game.players.first.id);

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Blackjack'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _game.isFinished
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              _DealerCard(view: view),
              const SizedBox(height: 20),
              for (final id in view.playerOrder)
                _PlayerCard(
                  name: _game.playerById(id).name,
                  isCurrent: view.currentPlayer == id,
                  hand: view.hands[id]!,
                  value: view.handValues[id]!,
                  status: view.statuses[id]!,
                  outcome: view.outcomes[id],
                  onHit: () => _submit(Hit(id)),
                  onStand: () => _submit(Stand(id)),
                ),
              if (_notice != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _notice!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              if (_game.isFinished) ...[
                const SizedBox(height: 8),
                RoundScores(
                  scores: _game.roundScores,
                  nameOf: (id) => _game.playerById(id).name,
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  child: const Text('Done'),
                ),
              ],
            ],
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
        content: const Text('The table is lost and nobody scores.'),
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

class _DealerCard extends StatelessWidget {
  final BlackjackView view;

  const _DealerCard({required this.view});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final revealed = view.dealerRevealed;
    final cards = revealed ? view.dealerFullHand! : [view.dealerUpCard];

    return Card(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Dealer', style: theme.textTheme.titleMedium),
                if (revealed)
                  Text(
                    '${view.dealerFinalValue!.total}'
                    '${view.dealerFinalValue!.isBust ? ' — bust' : ''}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final c in cards) _CardChip(card: c),
                if (!revealed) const _CardChip(card: null),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerCard extends StatelessWidget {
  final String name;
  final bool isCurrent;
  final List<PlayingCard> hand;
  final HandValue value;
  final HandStatus status;
  final RoundOutcome? outcome;
  final VoidCallback onHit;
  final VoidCallback onStand;

  const _PlayerCard({
    required this.name,
    required this.isCurrent,
    required this.hand,
    required this.value,
    required this.status,
    required this.outcome,
    required this.onHit,
    required this.onStand,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isCurrent
          ? theme.colorScheme.primaryContainer
          : theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(name, style: theme.textTheme.titleMedium),
                Text(
                  '${value.total}${value.isSoft ? ' soft' : ''}'
                  '${value.isBlackjack ? ' — Blackjack!' : ''}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [for (final c in hand) _CardChip(card: c)]),
            const SizedBox(height: 10),
            _statusLine(theme),
            if (isCurrent && status == HandStatus.playing) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onStand,
                      child: const Text('Stand'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: onHit,
                      child: const Text('Hit'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusLine(ThemeData theme) {
    final text = switch (outcome) {
      RoundOutcome.blackjackWin => 'Blackjack beats the dealer! +2',
      RoundOutcome.win => 'Beat the dealer — +1',
      RoundOutcome.push => 'Push — no points',
      RoundOutcome.lose => 'Lost to the dealer',
      RoundOutcome.bust => 'Busted',
      null => switch (status) {
        HandStatus.playing => 'Your move',
        HandStatus.stood => 'Standing',
        HandStatus.busted => 'Busted',
      },
    };
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _CardChip extends StatelessWidget {
  /// Null draws a face-down back, for the dealer's hidden hole card.
  final PlayingCard? card;

  const _CardChip({required this.card});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = card;

    return Container(
      width: 40,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c == null
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.surface,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: c == null
          ? Icon(Icons.help_outline, color: theme.colorScheme.onSecondaryContainer)
          : Text(
              '${c.rank.label}${c.suit.symbol}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: c.suit.isRed ? Colors.red : theme.colorScheme.onSurface,
              ),
            ),
    );
  }
}
