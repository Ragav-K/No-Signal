import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/session_controller.dart';
import '../../theme.dart';

class ScoreboardScreen extends StatelessWidget {
  const ScoreboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final ranked = session.ranked;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
        child: SafeArea(
          child: ranked.isEmpty
              ? const _EmptyScores()
              : ListView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
                  children: [
                    _Header(onReset: session.scores.isEmpty ? null : session.resetScores),
                    const SizedBox(height: 14),
                    const Icon(
                      Icons.emoji_events,
                      color: AppTheme.hueClassic,
                      size: 82,
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < ranked.length; i++)
                      _ScoreRow(
                        rank: i + 1,
                        name: ranked[i].name,
                        score: session.scoreOf(ranked[i].id),
                        leading: i == 0 && session.scoreOf(ranked[i].id) > 0,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback? onReset;
  const _Header({required this.onReset});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        Expanded(
          child: Text(
            'SCORES',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              shadows: const [Shadow(color: Colors.black, offset: Offset(2, 3))],
            ),
          ),
        ),
        TextButton(onPressed: onReset, child: const Text('Reset')),
      ],
    );
  }
}

class _ScoreRow extends StatelessWidget {
  final int rank;
  final String name;
  final int score;
  final bool leading;

  const _ScoreRow({
    required this.rank,
    required this.name,
    required this.score,
    required this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final color = switch (rank) {
      1 => AppTheme.ctaFill,
      2 => AppTheme.cyan,
      3 => AppTheme.hueSecrets,
      4 => const Color(0xFF74B843),
      _ => AppTheme.hueClassic,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: AppTheme.dashedPanel(
        fill: leading ? AppTheme.panelLight : AppTheme.panel,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$rank',
              style: const TextStyle(
                color: AppTheme.night,
                fontWeight: FontWeight.w900,
                fontSize: 20,
              ),
            ),
          ),
          const SizedBox(width: 12),
          CircleAvatar(
            backgroundColor: color,
            foregroundColor: AppTheme.night,
            child: Text(name.characters.first.toUpperCase()),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(name, style: Theme.of(context).textTheme.titleLarge),
          ),
          Text(
            '$score',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: color,
              fontSize: 34,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyScores extends StatelessWidget {
  const _EmptyScores();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.emoji_events_outlined, size: 82),
          const SizedBox(height: 18),
          Text('No players yet.', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to games'),
          ),
        ],
      ),
    );
  }
}
