import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/session_controller.dart';
import '../../theme.dart';

class PlayersScreen extends StatefulWidget {
  const PlayersScreen({super.key});

  @override
  State<PlayersScreen> createState() => _PlayersScreenState();
}

class _PlayersScreenState extends State<PlayersScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(SessionController session) {
    final ok = session.addPlayer(_controller.text);
    setState(() => _error = ok ? null : 'Enter a new, unused name');
    if (ok) {
      _controller.clear();
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
        child: SafeArea(
          child: Column(
            children: [
              _Header(
                title: 'Players',
                trailing: session.playerCount > 0
                    ? IconButton(
                        tooltip: 'Remove everyone',
                        icon: const Icon(Icons.group_remove_outlined),
                        onPressed: () => _confirmClear(context, session),
                      )
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _add(session),
                        decoration: InputDecoration(
                          hintText: 'Add a player',
                          errorText: _error,
                          prefixIcon: const Icon(Icons.person_add_alt),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 58,
                      height: 58,
                      child: FilledButton(
                        onPressed: () => _add(session),
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                        ),
                        child: const Icon(Icons.add),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: session.playerCount == 0
                    ? const _EmptyPlayers()
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 104),
                        itemCount: session.playerCount,
                        onReorderItem: session.reorder,
                        itemBuilder: (context, i) {
                          final p = session.players[i];
                          return _PlayerSticker(
                            key: ValueKey(p.id),
                            index: i,
                            name: p.name,
                            score: session.scoreOf(p.id),
                            onRename: () => _rename(context, session, p.id, p.name),
                            onRemove: () => session.removePlayer(p.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _rename(
    BuildContext context,
    SessionController session,
    String id,
    String current,
  ) async {
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename player'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name != null) session.renamePlayer(id, name);
  }

  Future<void> _confirmClear(
    BuildContext context,
    SessionController session,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove everyone?'),
        content: const Text('This clears the player list and all scores.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove all'),
          ),
        ],
      ),
    );
    if (yes == true) session.clearAll();
  }
}

class _Header extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const _Header({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Text(
              title.toUpperCase(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                shadows: const [
                  Shadow(color: Colors.black, offset: Offset(2, 3)),
                ],
              ),
            ),
          ),
          trailing ?? const SizedBox(width: 48),
        ],
      ),
    );
  }
}

class _PlayerSticker extends StatelessWidget {
  final int index;
  final String name;
  final int score;
  final VoidCallback onRename;
  final VoidCallback onRemove;

  const _PlayerSticker({
    super.key,
    required this.index,
    required this.name,
    required this.score,
    required this.onRename,
    required this.onRemove,
  });

  static const _colors = [
    AppTheme.ctaFill,
    AppTheme.cyan,
    AppTheme.hueSecrets,
    Color(0xFF74B843),
    AppTheme.hueClassic,
  ];

  @override
  Widget build(BuildContext context) {
    final color = _colors[index % _colors.length];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: AppTheme.dashedPanel(),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color,
          foregroundColor: AppTheme.night,
          child: Text(
            '${index + 1}',
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        title: Text(
          name,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        subtitle: score == 0 ? null : Text('$score pts'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (score != 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$score',
                  style: const TextStyle(
                    color: AppTheme.night,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            IconButton(icon: const Icon(Icons.edit), onPressed: onRename),
            IconButton(icon: const Icon(Icons.close), onPressed: onRemove),
            ReorderableDragStartListener(
              index: index,
              child: const Icon(Icons.drag_indicator),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyPlayers extends StatelessWidget {
  const _EmptyPlayers();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.table_restaurant_outlined,
              size: 96,
              color: AppTheme.ink.withOpacity(0.72),
            ),
            const SizedBox(height: 18),
            Text(
              'No players yet',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Add everyone at the table.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.ink.withOpacity(0.72)),
            ),
          ],
        ),
      ),
    );
  }
}
