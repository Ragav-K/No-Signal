import 'package:flutter/material.dart';

import '../../theme.dart';

/// Who speaks, in what order.
///
/// Added to the shell during Step 2 rather than living inside Imposter,
/// because Spyfall (questioning order) and Werewolf (night order) need the
/// same thing. Speaking order is a shell concern, not a game-specific one.
class TurnOrderList extends StatelessWidget {
  /// Display names, already in speaking order.
  final List<String> names;

  /// The person on the spot right now, if any.
  final int? activeIndex;

  final String leadLabel;

  const TurnOrderList({
    super.key,
    required this.names,
    this.activeIndex,
    this.leadLabel = 'Goes first',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < names.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: AppTheme.stickerBox(
                fill: i == activeIndex ? AppTheme.ctaFill : AppTheme.panel,
                borderColor: i == activeIndex
                    ? AppTheme.ink
                    : AppTheme.ink.withOpacity(0.22),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == activeIndex ? AppTheme.ink : AppTheme.cyan,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        color: AppTheme.night,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      names[i],
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  if (i == activeIndex)
                    Text(
                      leadLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppTheme.ink,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
