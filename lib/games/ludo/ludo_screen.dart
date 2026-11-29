import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/arcade_game_chrome.dart';
import '../../shell/widgets/round_scores.dart';
import 'ludo_controller.dart';
import 'ludo_engine.dart';
import 'ludo_state.dart';
import 'ludo_table.dart';

/// Ludo on one phone.
///
/// No handover gate, and that is the point rather than an omission: a Ludo
/// board is face up. Everybody can watch the whole game over your shoulder,
/// so the phone sits in the middle of the table and whoever's turn it is
/// reaches for it. Every other passed-phone game in this app exists to hide
/// something; this one has nothing to hide.
class LudoScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const LudoScreen({super.key, required this.args});

  @override
  State<LudoScreen> createState() => _LudoScreenState();
}

class _LudoScreenState extends State<LudoScreen> {
  late LudoController _game;
  bool _scoresApplied = false;
  String? _notice;

  /// Throws made so far, and what the last one showed. Worked out here from
  /// the seed this phone dealt, so nothing extra goes into anybody's view.
  int _throws = 0;
  ({int value, int count})? _lastThrow;

  @override
  void initState() {
    super.initState();
    _game = LudoController(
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

  void _submit(LudoMove move) {
    final mover = _game.currentPlayer;
    final ok = _game.submit(move);
    _notice = ok ? null : _game.lastRejection;
    if (!ok || move is! RollDice) return;
    final value = LudoEngine.diceFor(widget.args.seed, _throws++);
    setState(() {
      _lastThrow = (value: value, count: _throws);
      if (_game.currentPlayer != mover) {
        _notice = '${_game.playerById(mover).name} rolled $value. No move.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Whoever is on turn is holding the phone, so the table is drawn from
    // their seat. The same call a client makes for itself over the radio.
    final current = _game.currentPlayer;

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: ArcadeGameScaffold(
        title: 'Ludo',
        onClose: _game.isFinished ? () => Navigator.pop(context) : _confirmQuit,
        child: Column(
          children: [
            Expanded(
              child: LudoTable(
                view: _game.viewFor(current),
                me: current,
                nameOf: (id) => _game.playerById(id).name,
                onMove: _submit,
                notice: _notice,
                lastThrow: _lastThrow,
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
