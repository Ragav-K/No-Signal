import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import 'rummy_controller.dart';
import 'rummy_state.dart';
import 'rummy_table.dart';

/// Rummy on one phone, passed around.
///
/// Honestly, rummy is the game in this pack that most wants a phone each — the
/// arranging takes a while and everybody else is waiting. It works passed
/// around, and the handover gate keeps the hands private, but the networked
/// version is the one to play.
class RummyScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const RummyScreen({super.key, required this.args});

  @override
  State<RummyScreen> createState() => _RummyScreenState();
}

class _RummyScreenState extends State<RummyScreen> {
  late RummyController _game;
  bool _scoresApplied = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _game = RummyController(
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

  void _submit(RummyMove move) {
    final ok = _game.submit(move);
    // Unlike every other game, a refusal here is *expected* and useful: a
    // declaration that does not add up comes back with the reason.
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
          title: const Text('Rummy'),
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
      subtitle: view.hasDrawn
          ? 'You have picked up. Arrange, then throw one.'
          : 'Take a card from the deck or the open pile.',
      builder: (context, player) => RummyTable(
        view: view,
        me: player.id,
        nameOf: (id) => _game.playerById(id).name,
        onMove: _submit,
        notice: _notice,
      ),
    );
  }

  Widget _buildResult() {
    final winner = _game.winnerId!;

    return Column(
      children: [
        Expanded(
          child: RummyTable(
            view: _game.viewFor(winner),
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
