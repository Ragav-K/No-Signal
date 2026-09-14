import 'package:flutter/material.dart';

import '../../core/player.dart';
import '../../theme.dart';
import 'uno_state.dart';

/// The UNO table, from one player's seat.
///
/// **Used unchanged by the pass-and-play screen, by the host and by every
/// client.** It is given a [UnoView] and a callback and has no idea which.
///
/// That is only possible because the view is already exactly what one person
/// is allowed to see. There is no filtering in this file, no "if host" branch,
/// and no access to anybody else's cards — not by discipline, but because the
/// data was never handed over.
class UnoTable extends StatefulWidget {
  final UnoView view;

  /// Who is looking at this screen right now.
  ///
  /// On a passed phone this changes between turns; over the radio it never
  /// does. The widget does not care which.
  final PlayerId me;

  final String Function(PlayerId) nameOf;

  final void Function(UnoMove move) onMove;

  /// Shown when a move was refused.
  final String? notice;

  const UnoTable({
    super.key,
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
    this.notice,
  });

  @override
  State<UnoTable> createState() => _UnoTableState();
}

class _UnoTableState extends State<UnoTable> {
  /// Whether the player has armed "UNO!" for the card they are about to play.
  ///
  /// Kept here rather than in the engine because it is not part of the round —
  /// it is a button that is either pressed or not at the moment a card goes
  /// down, and the engine hears about it inside [PlayCard].
  bool _callUno = false;

  @override
  void didUpdateWidget(UnoTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A fresh hand size or a new player means the armed call is stale. Leaving
    // it set would silently say UNO on somebody else's behalf.
    if (oldWidget.me != widget.me ||
        oldWidget.view.yourHand.length != widget.view.yourHand.length) {
      _callUno = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        children: [
          if (widget.notice != null) _Notice(text: widget.notice!),
          _Opponents(
            view: view,
            me: widget.me,
            nameOf: widget.nameOf,
            onCatch: (target) =>
                widget.onMove(CatchUno(callerId: widget.me, targetId: target)),
          ),
          Expanded(child: _buildMiddle(context)),
          if (view.phase == UnoPhase.playing) _buildHand(context),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ the pile

  Widget _buildMiddle(BuildContext context) {
    final theme = Theme.of(context);
    final view = widget.view;

    if (view.phase == UnoPhase.finished) return _buildResult(context);

    return Center(
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                AppTheme.panelLight.withOpacity(.82),
                AppTheme.night.withOpacity(.72),
              ],
            ),
            border: Border.all(color: AppTheme.ink.withOpacity(.18), width: 2),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(child: CustomPaint(painter: _TableRingPainter())),
              Positioned(
                top: 22,
                child: _ActiveColourPill(
                  colour: view.activeColour,
                  clockwise: view.direction == 1,
                ),
              ),
              Transform.rotate(
                angle: -.12,
                child: _DrawPile(
                  count: view.drawPileCount,
                  enabled: view.yourTurn && !view.hasDrawn,
                  onTap: () => widget.onMove(DrawCard(widget.me)),
                ),
              ),
              Transform.translate(
                offset: const Offset(78, 0),
                child: Transform.rotate(
                  angle: .1,
                  child: _CardFace(card: view.topCard, size: _CardSize.large),
                ),
              ),
              Positioned(
                bottom: 22,
                left: 18,
                right: 18,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: view.yourTurn
                            ? AppTheme.ctaFill
                            : AppTheme.panelLight,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(.4),
                            offset: const Offset(2, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        view.yourTurn
                            ? (view.hasDrawn ? 'PLAY IT OR PASS' : 'YOUR TURN')
                            : "${widget.nameOf(view.currentPlayer)}'S TURN",
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                    if (view.yourTurn && view.hasDrawn) ...[
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () => widget.onMove(PassTurn(widget.me)),
                        child: const Text('PASS'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ your hand

  Widget _buildHand(BuildContext context) {
    final theme = Theme.of(context);
    final view = widget.view;
    final playable = view.playableIndices.toSet();

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.night.withOpacity(.74),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.ink.withOpacity(.16)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Text(
                  '${view.yourHand.length} '
                  '${view.yourHand.length == 1 ? "card" : "cards"}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const Spacer(),
                // Only offered when this move could actually take you to one
                // card. Offering it always trains people to ignore it.
                if (view.yourTurn && view.yourHand.length == 2)
                  FilterChip(
                    selected: _callUno,
                    onSelected: (v) => setState(() => _callUno = v),
                    selectedColor: AppTheme.ctaFill,
                    label: const Text('SAY UNO!'),
                  ),
              ],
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

  Future<void> _play(BuildContext context, int index, UnoCard card) async {
    UnoColour? colour;

    if (card.isWild) {
      colour = await _pickColour(context);
      if (colour == null) return; // Changed their mind.
    }

    widget.onMove(
      PlayCard(
        playerId: widget.me,
        handIndex: index,
        chosenColour: colour,
        callUno: _callUno,
      ),
    );
    if (mounted) setState(() => _callUno = false);
  }

  Future<UnoColour?> _pickColour(BuildContext context) =>
      showModalBottomSheet<UnoColour>(
        context: context,
        builder: (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Pick the next colour',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final c in [
                      UnoColour.red,
                      UnoColour.yellow,
                      UnoColour.green,
                      UnoColour.blue,
                    ])
                      GestureDetector(
                        onTap: () => Navigator.pop(context, c),
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: _colourOf(c),
                            borderRadius: BorderRadius.circular(12),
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
    final view = widget.view;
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
            winner == widget.me
                ? 'You went out!'
                : '${widget.nameOf(winner!)} went out',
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
                    Text(widget.nameOf(id)),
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

/// The other players: name, how many cards, and whether they are catchable.
class _Opponents extends StatelessWidget {
  final UnoView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;
  final void Function(PlayerId target) onCatch;

  const _Opponents({
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onCatch,
  });

  @override
  Widget build(BuildContext context) {
    final catchable = view.catchable.toSet();
    final said = view.saidUno.toSet();

    return SizedBox(
      height: 86,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        children: [
          for (final id in view.playerOrder)
            if (id != me)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  // Catching is open to everybody, at any time, including when
                  // it is not your turn. That is the point of it.
                  onTap: catchable.contains(id) ? () => onCatch(id) : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.panelLight.withOpacity(.68),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: id == view.currentPlayer
                            ? AppTheme.ctaFill
                            : AppTheme.ink.withOpacity(.24),
                        width: id == view.currentPlayer ? 2 : 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(.28),
                          offset: const Offset(2, 3),
                          blurRadius: 0,
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nameOf(id),
                          style: const TextStyle(
                            color: AppTheme.ink,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Row(
                          children: [
                            Icon(
                              Icons.style_outlined,
                              size: 14,
                              color: AppTheme.cyan,
                            ),
                            const SizedBox(width: 4),
                            Text('${view.handCounts[id] ?? 0}'),
                            if (said.contains(id)) ...[
                              const SizedBox(width: 8),
                              Text(
                                'UNO',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.lime,
                                ),
                              ),
                            ],
                            if (catchable.contains(id)) ...[
                              const SizedBox(width: 8),
                              Text(
                                'CATCH!',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: AppTheme.ctaFill,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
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
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (var i = 2; i >= 0; i--)
              Transform.translate(
                offset: Offset(i * 4.0, -i * 3.0),
                child: const _UnoBackCard(),
              ),
            Positioned.fill(
              child: Center(
                child: Text(
                  '$count',
                  style: const TextStyle(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnoBackCard extends StatelessWidget {
  const _UnoBackCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 74,
      height: 108,
      decoration: BoxDecoration(
        color: AppTheme.night,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppTheme.ink, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.38),
            offset: const Offset(2, 3),
            blurRadius: 0,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Container(
        width: 48,
        height: 28,
        decoration: BoxDecoration(
          color: AppTheme.ctaFill,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppTheme.hueClassic, width: 2),
        ),
        alignment: Alignment.center,
        child: const Text(
          'UNO',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
        ),
      ),
    );
  }
}

enum _CardSize { hand, large }

class _CardFace extends StatelessWidget {
  final UnoCard card;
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
    final background = _colourOf(card.colour);

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: dimmed ? 0.35 : 1,
        child: Container(
          width: big ? 84 : 74,
          height: big ? 120 : 108,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.ink, width: 3),
            boxShadow: [
              BoxShadow(
                blurRadius: 0,
                color: Colors.black.withOpacity(.45),
                offset: const Offset(3, 4),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Container(
            width: big ? 58 : 50,
            height: big ? 82 : 72,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.18),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withOpacity(.34)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: FittedBox(
                child: Text(
                  card.rank.label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppTheme.ink,
                    fontWeight: FontWeight.w900,
                    fontSize: card.rank.isNumber ? 44 : 21,
                    shadows: const [
                      Shadow(color: Colors.black, offset: Offset(2, 2)),
                    ],
                  ),
                ),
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

class _ActiveColourPill extends StatelessWidget {
  final UnoColour colour;
  final bool clockwise;

  const _ActiveColourPill({required this.colour, required this.clockwise});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: AppTheme.panel,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.ink.withOpacity(.26)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: _colourOf(colour),
              shape: BoxShape.circle,
              border: Border.all(color: AppTheme.ink.withOpacity(.75)),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _colourName(colour).toUpperCase(),
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          const SizedBox(width: 8),
          Icon(
            clockwise ? Icons.rotate_right : Icons.rotate_left,
            size: 18,
            color: AppTheme.ctaFill,
          ),
        ],
      ),
    );
  }
}

class _TableRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = AppTheme.ink.withOpacity(.07);
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(center, size.shortestSide * (.22 + i * .09), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Color _colourOf(UnoColour colour) => switch (colour) {
  UnoColour.red => const Color(0xFFD32F2F),
  UnoColour.yellow => const Color(0xFFF9A825),
  UnoColour.green => const Color(0xFF2E7D32),
  UnoColour.blue => const Color(0xFF1565C0),
  UnoColour.wild => const Color(0xFF212121),
};

String _colourName(UnoColour colour) => switch (colour) {
  UnoColour.red => 'Red',
  UnoColour.yellow => 'Yellow',
  UnoColour.green => 'Green',
  UnoColour.blue => 'Blue',
  // Only reachable before anybody has chosen, which cannot happen: the round
  // opens on a number card.
  UnoColour.wild => 'Any colour',
};
