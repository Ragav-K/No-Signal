import 'package:flutter/material.dart';

import '../../core/player.dart';
import 'rummy_cards.dart';
import 'rummy_melds.dart';
import 'rummy_state.dart';

/// The rummy table, from one player's seat.
///
/// Used unchanged by the pass-and-play screen, the host and every client.
///
/// It does one thing no other game's screen does: it lets you *arrange* your
/// hand, and it tells you what each group is as you build it. That calls
/// [classifyMeld] — engine logic, in a widget — which is worth being explicit
/// about. It is safe because the function is pure and because the only cards
/// this widget has are the player's own. Nobody learns anything they were not
/// already holding, and the host still checks the whole declaration itself
/// before the round can end.
class RummyTable extends StatefulWidget {
  final RummyView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;
  final void Function(RummyMove move) onMove;
  final String? notice;

  const RummyTable({
    super.key,
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
    this.notice,
  });

  @override
  State<RummyTable> createState() => _RummyTableState();
}

class _RummyTableState extends State<RummyTable> {
  /// The player's arrangement, as indices into their hand.
  ///
  /// Purely local. The engine is told about it only at the moment of a
  /// declaration, which is right: how you shuffle your cards about is nobody
  /// else's business and does not belong in shared state.
  List<List<int>> _groups = [];

  /// Cards currently picked out, loose.
  final _selected = <int>{};

  @override
  void didUpdateWidget(RummyTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The hand changed under us — a card drawn, a card thrown, or the phone
    // passed on. Indices no longer mean what they meant, so the arrangement
    // has to go rather than quietly pointing at the wrong cards.
    if (oldWidget.me != widget.me ||
        !_sameHand(oldWidget.view.yourHand, widget.view.yourHand)) {
      _groups = [];
      _selected.clear();
    }
  }

  bool _sameHand(List<RummyCard> a, List<RummyCard> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Set<int> get _grouped => {for (final g in _groups) ...g};

  List<int> get _loose => [
    for (var i = 0; i < widget.view.yourHand.length; i++)
      if (!_grouped.contains(i)) i,
  ];

  @override
  Widget build(BuildContext context) {
    final view = widget.view;

    if (view.phase == RummyPhase.finished) return _buildResult(context);

    return Column(
      children: [
        if (widget.notice != null) _Notice(text: widget.notice!),
        _TopBar(view: view, nameOf: widget.nameOf, me: widget.me),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPiles(context),
                const SizedBox(height: 16),
                _buildGroups(context),
                _buildLoose(context),
              ],
            ),
          ),
        ),
        _buildActions(context),
      ],
    );
  }

  // ------------------------------------------------------------ the piles

  Widget _buildPiles(BuildContext context) {
    final theme = Theme.of(context);
    final view = widget.view;
    final canDraw = view.yourTurn && !view.hasDrawn;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _PileButton(
          label: 'Deck',
          sub: '${view.drawPileCount} left',
          enabled: canDraw,
          onTap: () => widget.onMove(DrawFromDeck(widget.me)),
          child: Icon(
            Icons.layers_outlined,
            color: theme.colorScheme.onInverseSurface,
          ),
        ),
        const SizedBox(width: 16),
        _PileButton(
          label: 'Open',
          sub: view.openTop == null ? 'empty' : 'take it',
          enabled: canDraw && view.openTop != null,
          onTap: () => widget.onMove(DrawFromOpen(widget.me)),
          child: view.openTop == null
              ? const SizedBox.shrink()
              : _CardFace(card: view.openTop!, wildRank: view.wildRank),
        ),
        const SizedBox(width: 16),
        Column(
          children: [
            Text('Joker', style: theme.textTheme.labelSmall),
            const SizedBox(height: 4),
            _CardFace(card: view.wildCard, wildRank: null),
            const SizedBox(height: 4),
            Text(
              view.wildRank == null
                  ? 'jokers only'
                  : '${view.wildRank!.label}s are wild',
              style: theme.textTheme.labelSmall,
            ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ arranging

  Widget _buildGroups(BuildContext context) {
    if (_groups.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final view = widget.view;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var g = 0; g < _groups.length; g++)
          Builder(
            builder: (context) {
              final cards = [for (final i in _groups[g]) view.yourHand[i]];
              final kind = classifyMeld(cards, view.wildRank);

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: kind == null
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final card in cards)
                            _CardFace(card: card, wildRank: view.wildRank),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          // Live feedback while arranging. Being told "not a
                          // run or a set" as you build is worth ten times
                          // being told it when you declare.
                          kind?.label ?? 'not a meld',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: kind == null
                                ? theme.colorScheme.error
                                : theme.colorScheme.primary,
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() => _groups.removeAt(g)),
                          child: const Text('Undo'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildLoose(BuildContext context) {
    final view = widget.view;
    final loose = _loose;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your cards (${view.yourHand.length})',
          style: Theme.of(context).textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final i in loose)
              _CardFace(
                card: view.yourHand[i],
                wildRank: view.wildRank,
                selected: _selected.contains(i),
                // The one card you may not throw back, marked rather than
                // silently refused later.
                stuck: i == view.justTakenIndex,
                onTap: () => setState(() {
                  if (!_selected.remove(i)) _selected.add(i);
                }),
              ),
          ],
        ),
      ],
    );
  }

  // ------------------------------------------------------------ the buttons

  Widget _buildActions(BuildContext context) {
    final theme = Theme.of(context);
    final view = widget.view;

    if (!view.yourTurn) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          '${widget.nameOf(view.currentPlayer)} is playing',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    if (!view.hasDrawn) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Take a card from the deck or the open pile',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
      );
    }

    final canGroup = _selected.length >= 3;
    final oneSelected = _selected.length == 1;
    final throwIndex = oneSelected ? _selected.first : null;
    final canThrow = throwIndex != null && throwIndex != view.justTakenIndex;
    // Everything except the card being thrown is in a group.
    final canDeclare = canThrow && _loose.length == 1;

    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: canGroup
                      ? () => setState(() {
                          _groups.add(_selected.toList()..sort());
                          _selected.clear();
                        })
                      : null,
                  child: const Text('Group these'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonal(
                  onPressed: canThrow
                      ? () => widget.onMove(
                          Discard(playerId: widget.me, handIndex: throwIndex),
                        )
                      : null,
                  child: const Text('Throw'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: canDeclare
                ? () => widget.onMove(
                    Declare(
                      playerId: widget.me,
                      discardIndex: throwIndex,
                      groups: _groups,
                    ),
                  )
                : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: const Text('Throw and declare'),
          ),
          const SizedBox(height: 6),
          Text(
            canDeclare
                ? 'Two runs, one of them with no joker in it.'
                : 'Pick three or more cards to group them, or one to throw.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ the result

  Widget _buildResult(BuildContext context) {
    final theme = Theme.of(context);
    final view = widget.view;
    final winner = view.winnerId!;
    final owed = view.deadwood ?? const <PlayerId, int>{};

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Icon(
            Icons.emoji_events_outlined,
            size: 52,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 10),
          Text(
            winner == widget.me
                ? 'You declared!'
                : '${widget.nameOf(winner)} declared',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          // Everybody gets to see the winning hand. Losing hands stay private,
          // which is why only a number appears for them below.
          for (final group in view.winningGroups ?? const <List<RummyCard>>[])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final card in group)
                    _CardFace(card: card, wildRank: view.wildRank),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Text(
            'Caught holding',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (final id in view.playerOrder)
            if (id != winner)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(widget.nameOf(id)),
                    const SizedBox(width: 10),
                    Text(
                      '${owed[id] ?? 0}',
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

class _TopBar extends StatelessWidget {
  final RummyView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;

  const _TopBar({required this.view, required this.me, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final id in view.playerOrder)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: id == view.currentPlayer
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    width: id == view.currentPlayer ? 2 : 1,
                  ),
                ),
                child: Text(
                  '${id == me ? "You" : nameOf(id)} · '
                  '${view.handCounts[id] ?? 0}',
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PileButton extends StatelessWidget {
  final String label;
  final String sub;
  final bool enabled;
  final VoidCallback onTap;
  final Widget child;

  const _PileButton({
    required this.label,
    required this.sub,
    required this.enabled,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        Text(label, style: theme.textTheme.labelSmall),
        const SizedBox(height: 4),
        GestureDetector(
          onTap: enabled ? onTap : null,
          child: Opacity(
            opacity: enabled ? 1 : 0.4,
            child: Container(
              width: 54,
              height: 74,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: theme.colorScheme.inverseSurface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: child,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(sub, style: theme.textTheme.labelSmall),
      ],
    );
  }
}

class _CardFace extends StatelessWidget {
  final RummyCard card;
  final Rank? wildRank;
  final bool selected;
  final bool stuck;
  final VoidCallback? onTap;

  const _CardFace({
    required this.card,
    required this.wildRank,
    this.selected = false,
    this.stuck = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wild = isJoker(card, wildRank);

    final label = switch (card) {
      PrintedJoker() => 'JKR',
      SuitedCard(:final suit, :final rank) => '${rank.label}${suit.symbol}',
    };
    final colour = switch (card) {
      PrintedJoker() => theme.colorScheme.tertiary,
      SuitedCard(:final suit) =>
        suit.isRed ? const Color(0xFFC62828) : const Color(0xFF212121),
    };

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 50,
        height: 68,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: colour,
              ),
            ),
            // Marked so nobody has to remember which rank was turned.
            if (wild)
              Text(
                'wild',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.tertiary,
                ),
              ),
            if (stuck)
              Text(
                'kept',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
          ],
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
