import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'crazy_eights_controller.dart';
import 'crazy_eights_state.dart';
import 'crazy_eights_table.dart';

/// Crazy Eights on one phone, passed around the circle.
///
/// Same shape as [UnoScreen]: a [PlayerRelay] wrapped round a
/// [CrazyEightsTable]. On a shared phone a hand is only private while the
/// right person is holding it, so the handover gate is the entire privacy
/// mechanism.
class CrazyEightsScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const CrazyEightsScreen({super.key, required this.args});

  @override
  State<CrazyEightsScreen> createState() => _CrazyEightsScreenState();
}

class _CrazyEightsScreenState extends State<CrazyEightsScreen> {
  late CrazyEightsController _game;
  bool _scoresApplied = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _game = CrazyEightsController(
      setup: GameSetup(players: widget.args.players, seed: widget.args.seed),
    );
    _game.addListener(_onGameChanged);
  }

  @override
  void dispose() {
    _game.removeListener(_onGameChanged);
    _game.dispose();
    super.dispose();
  }

  void _onGameChanged() {
    if (!mounted) return;
    if (_game.isFinished && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  void _submit(CrazyEightsMove move) {
    final ok = _game.submit(move);
    // The table only offers legal moves, so a refusal here means a real bug
    // rather than a mis-tap. Show it instead of doing nothing.
    _notice = ok ? null : _game.lastRejection;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Crazy Eights'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _game.isFinished
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(child: _game.isFinished ? _buildResult() : _buildTurn()),
      ),
    );
  }

  Widget _buildTurn() {
    final current = _game.currentPlayer;
    final player = _game.playerById(current);
    final view = _game.viewFor(current);

    return PlayerRelay(
      player: player,
      subtitle:
          'You have ${view.yourHand.length} '
          '${view.yourHand.length == 1 ? "card" : "cards"}. '
          '${view.drawPileCount} left in the stock.',
      builder: (context, player) => CrazyEightsTable(
        // The view is fetched for whoever is holding the phone, so the
        // table shows their hand and nobody else's.
        view: view,
        me: player.id,
        nameOf: (id) => _game.playerById(id).name,
        onMove: _submit,
        notice: _notice,
      ),
    );
  }

  Widget _buildResult() {
    // Read the result through the winner's own view, like any other seat.
    final winner = _game.winnerId!;
    final view = _game.viewFor(winner);

    return Column(
      children: [
        Expanded(
          child: CrazyEightsTable(
            view: view,
            me: winner,
            nameOf: (id) => _game.playerById(id).name,
            onMove: (_) {},
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              RoundScores(
                scores: _game.roundScores,
                nameOf: (id) => _game.playerById(id).name,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmQuit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the round?'),
        content: const Text('The hands are lost and nobody scores.'),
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
