import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'tambola_controller.dart';
import 'tambola_state.dart';
import 'tambola_table.dart';

/// Tambola on one phone.
///
/// This is the game in the pack that most wants a phone each, and the
/// pass-and-play version is honest about it: the phone is the **caller's
/// board** — the big number, the ninety squares, the prizes gone — and it gets
/// handed over when somebody wants to look at their own ticket or shout for
/// something.
///
/// Handing it over goes through [PlayerRelay], because a ticket is the one
/// thing here that is private. Everything else on this screen is meant to be
/// seen from across the room.
class TambolaScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const TambolaScreen({super.key, required this.args});

  @override
  State<TambolaScreen> createState() => _TambolaScreenState();
}

class _TambolaScreenState extends State<TambolaScreen> {
  late TambolaController _game;
  bool _scoresApplied = false;
  String? _notice;

  /// Whose ticket is on screen, or null for the caller's board.
  PlayerId? _viewing;

  @override
  void initState() {
    super.initState();
    _game = TambolaController(
      setup: GameSetup(players: widget.args.players, seed: widget.args.seed),
    );
    _game.addListener(_onChanged);
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_game.isFinished && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  void _submit(TambolaMove move) {
    final ok = _game.submit(move);
    _notice = ok ? null : _game.lastRejection;
  }

  String _nameOf(PlayerId id) => _game.playerById(id).name;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Tambola'),
          leading: IconButton(
            icon: Icon(_viewing == null ? Icons.close : Icons.arrow_back),
            onPressed: _viewing != null
                ? () => setState(() {
                    _viewing = null;
                    _notice = null;
                  })
                : (_game.isFinished
                      ? () => Navigator.pop(context)
                      : _confirmQuit),
          ),
        ),
        body: SafeArea(
          child: _viewing == null ? _buildCallerBoard() : _buildTicket(),
        ),
      ),
    );
  }

  /// The caller's view, which is also the board everybody watches.
  Widget _buildCallerBoard() {
    final caller = _game.callerId;

    return Column(
      children: [
        Expanded(
          child: TambolaTable(
            view: _game.viewFor(caller),
            me: caller,
            nameOf: _nameOf,
            onMove: _submit,
            notice: _notice,
          ),
        ),
        if (_game.isFinished)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              children: [
                RoundScores(scores: _game.roundScores, nameOf: _nameOf),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  child: const Text('Done'),
                ),
              ],
            ),
          )
        else
          _ticketPicker(),
      ],
    );
  }

  Widget _ticketPicker() {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      color: theme.colorScheme.surfaceContainer,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hand the phone over',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final player in _game.players)
                ActionChip(
                  label: Text(player.name),
                  onPressed: () => setState(() {
                    _viewing = player.id;
                    _notice = null;
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// One player's ticket, behind a handover gate.
  Widget _buildTicket() {
    final id = _viewing!;

    return PlayerRelay(
      player: _game.playerById(id),
      subtitle: 'Your ticket. Cross off what has been called.',
      builder: (context, player) => TambolaTable(
        // Their own view — their fifteen numbers and their own marks, exactly
        // what a client would be sent over the radio.
        view: _game.viewFor(player.id),
        me: player.id,
        nameOf: _nameOf,
        onMove: _submit,
        notice: _notice,
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the game?'),
        content: const Text('The tickets are lost and nobody scores.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }
}
