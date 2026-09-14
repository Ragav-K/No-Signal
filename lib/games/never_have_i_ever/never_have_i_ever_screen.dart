import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'never_have_i_ever_controller.dart';
import 'never_have_i_ever_state.dart';

/// Never Have I Ever: statement -> who owns up -> next, until someone runs out
/// of fingers.
///
/// The confession list is a multi-select rather than a pass-the-phone loop,
/// because the group answers simultaneously and out loud — that simultaneity
/// is the game. Passing the phone round to collect private admissions would
/// turn a noisy shared moment into a queue.
class NeverHaveIEverScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const NeverHaveIEverScreen({super.key, required this.args});

  @override
  State<NeverHaveIEverScreen> createState() => _NeverHaveIEverScreenState();
}

class _NeverHaveIEverScreenState extends State<NeverHaveIEverScreen> {
  late NeverHaveIEverController _game;
  bool _scoresApplied = false;

  /// Who has been tapped for the statement currently on screen. UI-only —
  /// the engine hears about it once, when the group is done owning up.
  final Set<PlayerId> _selected = {};

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  NeverHaveIEverController _newGame(int seed) {
    final game = NeverHaveIEverController(
      setup: GameSetup(players: widget.args.players, seed: seed),
    );
    game.addListener(_onChanged);
    return game;
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  void _submitConfessions() {
    final confessors = {..._selected};
    setState(_selected.clear);
    _game.submit(RecordConfessions(confessors));
  }

  @override
  Widget build(BuildContext context) {
    final finished = _game.phase == NeverHaveIEverPhase.result;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Never Have I Ever'),
        actions: [
          if (!finished)
            TextButton(
              onPressed: () => _game.submit(const EndGame()),
              child: const Text('Finish'),
            ),
        ],
      ),
      body: SafeArea(child: finished ? _buildResult() : _buildStatement()),
    );
  }

  Widget _buildStatement() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Text(
                  'Never have I ever…',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  view.currentStatement,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Tap everyone who has', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                for (final p in _game.players)
                  _ConfessionTile(
                    name: p.name,
                    fingersLeft:
                        view.fingerLimit - (view.confessions[p.id] ?? 0),
                    fingerLimit: view.fingerLimit,
                    selected: _selected.contains(p.id),
                    onTap: () => setState(() {
                      if (!_selected.remove(p.id)) _selected.add(p.id);
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _submitConfessions,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(
              _selected.isEmpty
                  ? 'Nobody — next statement'
                  : 'Put ${_selected.length} finger'
                        '${_selected.length == 1 ? '' : 's'} down',
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () {
              setState(_selected.clear);
              _game.submit(const SkipStatement());
            },
            child: const Text('Skip this one'),
          ),
        ],
      ),
    );
  }

  Widget _buildResult() {
    final view = _game.viewFor(_game.players.first.id);
    final theme = Theme.of(context);
    final out = view.eliminated.map((id) => _game.playerById(id).name).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Icon(
            Icons.back_hand_outlined,
            size: 56,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            out.isEmpty
                ? 'Called it a night'
                : '${out.join(' and ')} ran out of fingers',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 24),
          for (final p in _game.players)
            ListTile(
              title: Text(p.name),
              trailing: Text(
                '${view.confessions[p.id] ?? 0} / ${view.fingerLimit}',
                style: theme.textTheme.titleMedium,
              ),
            ),
          const SizedBox(height: 16),
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: _game.roundScores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Back to games'),
          ),
        ],
      ),
    );
  }
}

class _ConfessionTile extends StatelessWidget {
  final String name;
  final int fingersLeft;
  final int fingerLimit;
  final bool selected;
  final VoidCallback onTap;

  const _ConfessionTile({
    required this.name,
    required this.fingersLeft,
    required this.fingerLimit,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final low = fingersLeft <= 3;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: selected ? scheme.primary : scheme.outlineVariant,
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(name, style: theme.textTheme.titleMedium)),
                Text(
                  '$fingersLeft left',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: low ? scheme.error : scheme.onSurfaceVariant,
                    fontWeight: low ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
