import 'package:flutter/material.dart';

import '../../core/player.dart';
import '../../theme.dart';

class VotePanel extends StatefulWidget {
  final List<Player> candidates;
  final PlayerId? excluding;
  final String title;
  final String confirmLabel;
  final void Function(PlayerId chosen) onSubmit;

  const VotePanel({
    super.key,
    required this.candidates,
    required this.onSubmit,
    this.excluding,
    this.title = 'Who do you accuse?',
    this.confirmLabel = 'Lock in vote',
  });

  @override
  State<VotePanel> createState() => _VotePanelState();
}

class _VotePanelState extends State<VotePanel> {
  PlayerId? _selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = widget.candidates
        .where((p) => p.id != widget.excluding)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.title.toUpperCase(),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 1.45,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
            ),
            itemCount: options.length,
            itemBuilder: (context, i) {
              final p = options[i];
              return _VoteTile(
                player: p,
                selected: p.id == _selected,
                onTap: () => setState(() => _selected = p.id),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _selected == null
              ? null
              : () => widget.onSubmit(_selected!),
          icon: const Icon(Icons.how_to_vote_rounded),
          label: Text(widget.confirmLabel.toUpperCase()),
        ),
      ],
    );
  }
}

class _VoteTile extends StatelessWidget {
  final Player player;
  final bool selected;
  final VoidCallback onTap;

  const _VoteTile({
    required this.player,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.stickerBox(
        fill: selected ? AppTheme.ctaFill : AppTheme.panel,
        borderColor: selected ? AppTheme.ink : AppTheme.ink.withOpacity(0.28),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.cornerRadius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: selected ? AppTheme.ink : AppTheme.cyan,
                  foregroundColor: AppTheme.night,
                  child: Text(player.name.characters.first.toUpperCase()),
                ),
                const SizedBox(height: 8),
                Text(
                  player.name,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (selected)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Icon(Icons.check_circle, color: AppTheme.ink),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
