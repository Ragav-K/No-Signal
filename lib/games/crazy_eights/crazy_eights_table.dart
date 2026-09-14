import 'package:flutter/material.dart';

import '../../core/player.dart';
import 'crazy_eights_state.dart';

/// The Crazy Eights table, from one player's seat.
///
/// **Used unchanged by the pass-and-play screen and, were this game ever
/// networked, by the host and every client.** It is given a
/// [CrazyEightsView] and a callback and has no idea which — the same shape
/// as [UnoTable], for the same reason: the view is already exactly what one
/// person is allowed to see.
class CrazyEightsTable extends StatelessWidget {
  final CrazyEightsView view;

  /// Who is looking at this screen right now.
  final PlayerId me;

  final String Function(PlayerId) nameOf;

  final void Function(CrazyEightsMove move) onMove;

  /// Shown when a move was refused.
  final String? notice;

  const CrazyEightsTable({
    super.key,
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
    this.notice,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (notice != null) _Notice(text: notice!),
        _Opponents(view: view, me: me, nameOf: nameOf),
        Expanded(child: _buildMiddle(context)),
        if (view.phase == CrazyEightsPhase.playing) _buildHand(context),
      ],
    );
  }

  // ------------------------------------------------------------ the pile

  Widget _buildMiddle(BuildContext context) {
    final theme = Theme.of(context);

    if (view.phase == CrazyEightsPhase.finished) return _buildResult(context);

    final canDraw =
        view.yourTurn && !view.hasDrawn && view.playableIndices.isEmpty;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _DrawPile(
              count: view.drawPileCount,
              enabled: canDraw,
              onTap: () => onMove(DrawCard(me)),
            ),
            const SizedBox(width: 28),
            _CardFace(card: view.topCard, size: _CardSize.large),
          ],
        ),
        const SizedBox(height: 16),
        // After an eight the top card's own suit no longer governs play, so
        // the suit in force has to be said out loud somewhere.
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              view.effectiveSuit.symbol,
              style: TextStyle(
                fontSize: 18,
                color: _suitColour(context, view.effectiveSuit),
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${view.effectiveSuit.label} is in play',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          view.yourTurn
              ? (canDraw ? 'No legal play — draw' : 'Your turn')
              : 'Waiting for ${nameOf(view.currentPlayer)}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: view.yourTurn
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------ your hand

  Widget _buildHand(BuildContext context) {
    final theme = Theme.of(context);
    final playable = view.playableIndices.toSet();

    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              '${view.yourHand.length} '
              '${view.yourHand.length == 1 ? "card" : "cards"}',
              style: theme.textTheme.labelLarge,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 118,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: view.yourHand.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final card = view.yourHand[i];
                final canPlay = playable.contains(i);
                return _CardFace(
                  card: card,
                  size: _CardSize.hand,
                  dimmed: view.yourTurn && !canPlay,
                  onTap: canPlay ? () => _play(context, i, card) : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _play(BuildContext context, int index, PlayingCard card) async {
    CardSuit? suit;

    if (card.isEight) {
      suit = await _pickSuit(context);
      if (suit == null) return; // Changed their mind.
    }

    onMove(PlayCard(playerId: me, handIndex: index, declaredSuit: suit));
  }

  Future<CardSuit?> _pickSuit(BuildContext context) =>
      showModalBottomSheet<CardSuit>(
        context: context,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Pick the next suit',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final s in CardSuit.values)
                      GestureDetector(
                        onTap: () => Navigator.pop(context, s),
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.outline,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            s.symbol,
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              color: _suitColour(context, s),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );

  // ------------------------------------------------------------ the result

  Widget _buildResult(BuildContext context) {
    final theme = Theme.of(context);
    final winner = view.winnerId;
    final points = view.handPoints ?? const <PlayerId, int>{};

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Icon(
            Icons.emoji_events_outlined,
            size: 56,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 12),
          Text(
            winner == me ? 'You went out!' : '${nameOf(winner!)} went out',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Text(
            'Left in everyone\'s hands',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          for (final id in view.playerOrder)
            if (id != winner)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(nameOf(id)),
                    const SizedBox(width: 10),
                    Text(
                      '${points[id] ?? 0}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// The other players: name and how many cards they hold.
class _Opponents extends StatelessWidget {
  final CrazyEightsView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;

  const _Opponents({required this.view, required this.me, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 78,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          for (final id in view.playerOrder)
            if (id != me)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: id == view.currentPlayer
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outlineVariant,
                      width: id == view.currentPlayer ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(nameOf(id), style: theme.textTheme.labelLarge),
                      Row(
                        children: [
                          Icon(
                            Icons.style_outlined,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text('${view.handCounts[id] ?? 0}'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _DrawPile extends StatelessWidget {
  final int count;
  final bool enabled;
  final VoidCallback onTap;

  const _DrawPile({
    required this.count,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          width: 74,
          height: 108,
          decoration: BoxDecoration(
            color: theme.colorScheme.inverseSurface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.layers_outlined,
                color: theme.colorScheme.onInverseSurface,
              ),
              const SizedBox(height: 6),
              Text(
                '$count',
                style: TextStyle(color: theme.colorScheme.onInverseSurface),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _CardSize { hand, large }

class _CardFace extends StatelessWidget {
  final PlayingCard card;
  final _CardSize size;
  final bool dimmed;
  final VoidCallback? onTap;

  const _CardFace({
    required this.card,
    required this.size,
    this.dimmed = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final big = size == _CardSize.large;
    final colour = _suitColour(context, card.suit);

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: dimmed ? 0.35 : 1,
        child: Container(
          width: big ? 84 : 74,
          height: big ? 120 : 108,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(
                blurRadius: 4,
                color: Colors.black26,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: FittedBox(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    card.rank.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colour,
                      fontWeight: FontWeight.w900,
                      fontSize: 28,
                    ),
                  ),
                  Text(
                    card.suit.symbol,
                    style: TextStyle(color: colour, fontSize: 24),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String text;
  const _Notice({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.all(10),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: theme.colorScheme.onErrorContainer),
      ),
    );
  }
}

Color _suitColour(BuildContext context, CardSuit suit) => suit.isRed
    ? const Color(0xFFD32F2F)
    : Theme.of(context).colorScheme.onSurfaceContainerLike;

extension on ColorScheme {
  // Named to make the black-suit choice explicit rather than reaching for
  // some unrelated scheme colour that happens to be dark.
  Color get onSurfaceContainerLike => brightness == Brightness.dark
      ? Colors.white
      : Colors.black87;
}
