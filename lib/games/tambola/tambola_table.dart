import 'package:flutter/material.dart';

import '../../core/player.dart';
import 'tambola_state.dart';
import 'tambola_ticket.dart';

/// The tambola table, from one player's seat.
///
/// Your ticket, the number just called, the board of ninety, and the prizes
/// still going. The caller gets one extra button and nothing else — the game
/// looks the same from every chair, which is the point of a caller.
class TambolaTable extends StatelessWidget {
  final TambolaView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;
  final void Function(TambolaMove move) onMove;
  final String? notice;

  const TambolaTable({
    super.key,
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
    this.notice,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        if (notice != null)
          Container(
            width: double.infinity,
            color: theme.colorScheme.errorContainer,
            padding: const EdgeInsets.all(10),
            child: Text(
              notice!,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
            children: [
              _Called(view: view),
              const SizedBox(height: 16),
              _TicketGrid(view: view, onMove: onMove, me: me),
              const SizedBox(height: 16),
              _Prizes(view: view, me: me, nameOf: nameOf, onMove: onMove),
              const SizedBox(height: 16),
              _Board(view: view),
            ],
          ),
        ),
        if (view.youAreCaller && view.winnerId == null)
          Container(
            color: theme.colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: FilledButton(
              onPressed: view.numbersLeft == 0
                  ? null
                  : () => onMove(CallNumber(me)),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(54),
              ),
              child: Text(
                view.numbersLeft == 0
                    ? 'All ninety called'
                    : 'Call the next number',
              ),
            ),
          ),
      ],
    );
  }
}

/// The number just called, big, plus the last few before it.
class _Called extends StatelessWidget {
  final TambolaView view;
  const _Called({required this.view});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final recent = view.called.reversed.skip(1).take(5).toList();

    return Row(
      children: [
        Container(
          width: 92,
          height: 92,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: theme.colorScheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Text(
            view.lastCalled?.toString() ?? '—',
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                view.youAreCaller ? 'You are calling' : 'Called',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final n in recent)
                    Text(
                      '$n',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${view.numbersLeft} left in the bag',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Three rows of nine. Tap a number to cross it off.
class _TicketGrid extends StatelessWidget {
  final TambolaView view;
  final PlayerId me;
  final void Function(TambolaMove move) onMove;

  const _TicketGrid({
    required this.view,
    required this.me,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final called = view.called.toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your ticket · ${view.yourCalledCount} of $kTicketNumbers',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              for (var r = 0; r < kTicketRows; r++)
                Row(
                  children: [
                    for (var c = 0; c < kTicketCols; c++)
                      Expanded(
                        child: _cell(
                          context: context,
                          number: view.yourTicket[r][c],
                          isCalled: called.contains(view.yourTicket[r][c]),
                          isMarked: view.yourMarks.contains(
                            view.yourTicket[r][c],
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cell({
    required BuildContext context,
    required int? number,
    required bool isCalled,
    required bool isMarked,
  }) {
    final theme = Theme.of(context);

    if (number == null) {
      return const AspectRatio(aspectRatio: 1, child: SizedBox.shrink());
    }

    return Padding(
      padding: const EdgeInsets.all(2),
      child: AspectRatio(
        aspectRatio: 1,
        child: GestureDetector(
          // Only a number that has actually been called can be crossed off.
          onTap: isCalled
              ? () => onMove(ToggleMark(playerId: me, number: number))
              : null,
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isMarked
                  ? theme.colorScheme.primary
                  : theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                // A number that has come up but not been crossed off gets a
                // ring — the nudge that stops you missing your own line.
                color: isCalled && !isMarked
                    ? theme.colorScheme.primary
                    : Colors.transparent,
                width: 2,
              ),
            ),
            child: FittedBox(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  '$number',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: isMarked
                        ? theme.colorScheme.onPrimary
                        : theme.colorScheme.onSurface,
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

/// The six prizes: what is gone, and what you can shout for.
class _Prizes extends StatelessWidget {
  final TambolaView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;
  final void Function(TambolaMove move) onMove;

  const _Prizes({
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Prizes', style: theme.textTheme.labelLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final prize in TambolaPrize.values)
              Builder(
                builder: (context) {
                  final winner = view.claimed[prize];

                  if (winner != null) {
                    return Chip(
                      avatar: const Icon(Icons.check, size: 16),
                      label: Text(
                        '${prize.label} · '
                        '${winner == me ? "you" : nameOf(winner)}',
                      ),
                    );
                  }

                  // Everything open is offered to everybody. The engine works
                  // out whether the claim stands, and says why if it does not
                  // — which is the whole point of shouting too early.
                  return ActionChip(
                    label: Text(prize.label),
                    onPressed: view.winnerId != null
                        ? null
                        : () => onMove(ClaimPrize(playerId: me, prize: prize)),
                  );
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// All ninety numbers, the ones called filled in.
class _Board extends StatelessWidget {
  final TambolaView view;
  const _Board({required this.view});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final called = view.called.toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'The board',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: kMaxNumber,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 10,
            mainAxisSpacing: 3,
            crossAxisSpacing: 3,
          ),
          itemBuilder: (context, i) {
            final n = i + 1;
            final out = called.contains(n);
            return Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: out
                    ? theme.colorScheme.secondaryContainer
                    : theme.colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(5),
              ),
              child: FittedBox(
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Text(
                    '$n',
                    style: TextStyle(
                      color: out
                          ? theme.colorScheme.onSecondaryContainer
                          : theme.colorScheme.onSurfaceVariant,
                      fontWeight: out ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
