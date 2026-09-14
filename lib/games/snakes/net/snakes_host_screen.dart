import 'package:flutter/material.dart';

import '../../../core/game_setup.dart';
import '../../../core/player.dart';
import '../../../net/host_session.dart';
import '../../../net/hosted_game.dart';
import '../snakes_controller.dart';
import '../snakes_state.dart';
import '../snakes_table.dart';

/// The host's side of a networked Snakes round.
///
/// The fifth game over the radio, and the second to run on the seeded dice.
/// [HostedGame] is still untouched.
///
/// The throw comes out of the seed and a counter that live only on this
/// device, so a client cannot choose its own number — it can only ask.
class SnakesHostScreen extends StatefulWidget {
  final HostSession session;
  final int seed;

  const SnakesHostScreen({
    super.key,
    required this.session,
    required this.seed,
  });

  static const gameId = 'snakes';

  @override
  State<SnakesHostScreen> createState() => _SnakesHostScreenState();
}

class _SnakesHostScreenState extends State<SnakesHostScreen> {
  late final HostedGame<SnakesState, SnakesMove, SnakesView> _game;

  @override
  void initState() {
    super.initState();

    _game = HostedGame(
      widget.session,
      SnakesController(
        setup: GameSetup(players: widget.session.players, seed: widget.seed),
      ),
      gameId: SnakesHostScreen.gameId,
    );

    _game.addListener(_onChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _game.start(seed: widget.seed);
    });
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Snakes'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(child: Text('Host')),
          ),
        ],
      ),
      body: SafeArea(
        child: SnakesTable(
          // The whole board, which everybody is entitled to see. What this
          // widget never touches is the seed and the throw counter — the two
          // numbers that would let anybody read the dice for the rest of the
          // game.
          view: _game.hostView,
          me: _game.hostPlayerId,
          nameOf: _nameOf,
          onMove: _game.submitLocal,
          notice: _game.lastRejection,
        ),
      ),
    );
  }

  String _nameOf(PlayerId id) {
    for (final p in _game.players) {
      if (p.id == id) return p.name;
    }
    return 'Player';
  }
}
