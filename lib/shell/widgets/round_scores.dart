import 'package:flutter/material.dart';

import '../../core/player.dart';
import '../../theme.dart';

class RoundScores extends StatelessWidget {
  final Map<PlayerId, int> scores;
  final String Function(PlayerId) nameOf;
  final String emptyLabel;

  const RoundScores({
    super.key,
    required this.scores,
    required this.nameOf,
    this.emptyLabel = 'Nobody scored.',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (scores.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: AppTheme.dashedPanel(),
        child: Text(
          emptyLabel,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: AppTheme.ink.withOpacity(0.72),
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    final entries = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.stickerBox(
        fill: AppTheme.panel,
        borderColor: AppTheme.ink.withOpacity(0.32),
      ),
      child: Column(
        children: [
          Text(
            'ROUND SCORES',
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppTheme.cyan,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 10),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: e.value > 0
                        ? AppTheme.ctaFill
                        : AppTheme.panelLight,
                    foregroundColor: AppTheme.ink,
                    child: Text(
                      nameOf(e.key).characters.first.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      nameOf(e.key),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.lime,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppTheme.ink.withOpacity(.55)),
                    ),
                    child: Text(
                      '+${e.value}',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: AppTheme.night,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
