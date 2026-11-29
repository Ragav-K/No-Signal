import 'package:flutter/material.dart';

import '../../core/player.dart';
import '../../shell/widgets/rolling_die.dart';
import '../../theme.dart';
import 'ludo_board.dart';
import 'ludo_state.dart';

/// The Ludo table, from one player's seat.
///
/// Used unchanged by the pass-and-play screen, the host and every client.
class LudoTable extends StatelessWidget {
  final LudoView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;
  final void Function(LudoMove move) onMove;
  final String? notice;

  /// The last throw and a number that changes with every throw. Only the
  /// shared phone passes this, so a roll that could not be used is still
  /// seen. Over the radio it stays null.
  final ({int value, int count})? lastThrow;

  const LudoTable({
    super.key,
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
    this.notice,
    this.lastThrow,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        children: [
          if (notice != null) _Notice(text: notice!),
          _Seats(view: view, me: me, nameOf: nameOf),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.panel.withOpacity(.72),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppTheme.ink.withOpacity(.18)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(.32),
                        offset: const Offset(3, 4),
                        blurRadius: 0,
                      ),
                    ],
                  ),
                  child: LudoBoard(
                    view: view,
                    onTapToken: (i) =>
                        onMove(MoveToken(playerId: me, tokenIndex: i)),
                  ),
                ),
              ),
            ),
          ),
          _Controls(
            view: view,
            me: me,
            nameOf: nameOf,
            onMove: onMove,
            lastThrow: lastThrow,
          ),
        ],
      ),
    );
  }
}

class _Seats extends StatelessWidget {
  final LudoView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;

  const _Seats({required this.view, required this.me, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          for (final id in view.playerOrder)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: AppTheme.panel.withOpacity(.8),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: id == view.currentPlayer
                        ? colourOf(view.colours[id]!)
                        : AppTheme.ink.withOpacity(.2),
                    width: id == view.currentPlayer ? 2 : 1,
                  ),
                  boxShadow: [
                    if (id == view.currentPlayer)
                      BoxShadow(
                        color: colourOf(view.colours[id]!).withOpacity(.24),
                        blurRadius: 12,
                      ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: colourOf(view.colours[id]!),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      '${id == me ? "You" : nameOf(id)} · '
                      '${view.homeCounts[id] ?? 0}/4',
                      style: theme.textTheme.labelMedium,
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

/// The dice, and whatever the player is meant to do next.
class _Controls extends StatelessWidget {
  final LudoView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;
  final void Function(LudoMove move) onMove;
  final ({int value, int count})? lastThrow;

  const _Controls({
    this.lastThrow,
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (view.winnerId != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.emoji_events_outlined,
              size: 44,
              color: colourOf(view.colours[view.winnerId!]!),
            ),
            const SizedBox(height: 8),
            Text(
              view.winnerId == me
                  ? 'You got all four home!'
                  : '${nameOf(view.winnerId!)} got all four home',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final waiting = !view.yourTurn;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.panel.withOpacity(.92),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.ink.withOpacity(.18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.35),
            offset: const Offset(3, 4),
            blurRadius: 0,
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Dice(
                value: lastThrow?.value ?? view.pendingRoll,
                // Without a throw count, pendingRoll passes through null
                // between rolls and so signals a new one by itself.
                rollSignature: lastThrow?.count ?? view.pendingRoll,
                colour: view.yourColour,
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Text(
                  _instruction(),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: waiting
                        ? AppTheme.ink.withOpacity(.62)
                        : AppTheme.ink,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(
            // Rolling is the only button. Moving is done by tapping the token
            // you want, on the board, which is how you would do it with a hand.
            onPressed: view.yourTurn && view.pendingRoll == null
                ? () => onMove(RollDice(me))
                : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              backgroundColor: colourOf(view.yourColour),
              foregroundColor: AppTheme.ink,
            ),
            child: const Text('ROLL'),
          ),
          if (view.consecutiveSixes > 0) ...[
            const SizedBox(height: 6),
            Text(
              view.consecutiveSixes == kMaxSixes - 1
                  ? 'One more six and you lose the turn'
                  : '${view.consecutiveSixes} six in a row',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.lime,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _instruction() {
    if (!view.yourTurn) return '${nameOf(view.currentPlayer)} is playing';
    if (view.pendingRoll == null) return 'Your turn — roll the dice';
    if (view.yourLegalMoves.length == 1) return 'Tap the token that lights up';
    return 'Tap a token to move it ${view.pendingRoll}';
  }
}

/// A die face in the current player's colour. Pips, because a numeral on a
/// die looks wrong. The tumble animation lives in [RollingDie]; this is just
/// Ludo's choice of colours and the signal for when a new roll happened.
class _Dice extends StatelessWidget {
  final int? value;
  final Object? rollSignature;
  final LudoColour colour;

  const _Dice({
    required this.value,
    required this.rollSignature,
    required this.colour,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RollingDie(
      value: value,
      rollSignature: rollSignature,
      faceColor: value == null ? AppTheme.panelLight : colourOf(colour),
      pipColor: Colors.white,
      borderColor: AppTheme.ink,
      borderWidth: 2,
      size: 64,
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
