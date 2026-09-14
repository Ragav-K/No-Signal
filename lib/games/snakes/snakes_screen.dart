import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/arcade_game_chrome.dart';
import '../../shell/widgets/round_scores.dart';
import 'snakes_controller.dart';
import 'snakes_state.dart';
import 'snakes_table.dart';

/// Snakes and Ladders on one phone.
///
/// No handover gate, for the same reason as Ludo: the board is face up and
/// there is nothing on it to hide. The phone sits in the middle and whoever is
/// next reaches over and throws.
class SnakesScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const SnakesScreen({super.key, required this.args});

  @override
  State<SnakesScreen> createState() => _SnakesScreenState();
}

class _SnakesScreenState extends State<SnakesScreen> {
  late SnakesController _game;
  bool _scoresApplied = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _game = SnakesController(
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

  void _submit(SnakesMove move) {
    final ok = _game.submit(move);
    _notice = ok ? null : _game.lastRejection;
  }

  @override
  Widget build(BuildContext context) {
    final current = _game.currentPlayer;

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: ArcadeGameScaffold(
        title: 'Snakes',
        onClose: _game.isFinished ? () => Navigator.pop(context) : _confirmQuit,
        child: Column(
          children: [
            Expanded(
              child: SnakesTable(
                view: _game.viewFor(current),
                me: current,
                nameOf: (id) => _game.playerById(id).name,
                onMove: _submit,
                notice: _notice,
              ),
            ),
            if (_game.isFinished)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  children: [
                    RoundScores(
                      scores: _game.roundScores,
                      nameOf: (id) => _game.playerById(id).name,
                    ),
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmQuit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the game?'),
        content: const Text('The board is lost and nobody scores.'),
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
