import 'package:flutter/material.dart';

/// The status line every solo game shows above its board.
class SoloHeader extends StatelessWidget {
  final String message;
  final String score;
  final VoidCallback onRestart;

  const SoloHeader({
    super.key,
    required this.message,
    required this.score,
    required this.onRestart,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(message, style: Theme.of(context).textTheme.titleMedium),
      ),
      const SizedBox(width: 8),
      Text(score, style: Theme.of(context).textTheme.titleLarge),
      IconButton(
        tooltip: 'Restart',
        onPressed: onRestart,
        icon: const Icon(Icons.refresh_rounded),
      ),
    ],
  );
}
