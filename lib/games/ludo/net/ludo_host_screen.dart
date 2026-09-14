import 'package:flutter/material.dart';

import '../../../core/game_setup.dart';
import '../../../core/player.dart';
import '../../../net/host_session.dart';
import '../../../net/hosted_game.dart';
import '../ludo_controller.dart';
import '../ludo_state.dart';
import '../ludo_table.dart';

/// The host's side of a networked Ludo round.
///
/// The fourth game over the radio, and the first with dice. [HostedGame] was
/// written once in Step 9 for a word game and has not changed since.
///
/// Ludo is the one that most needs a host: the seed and the roll counter live
/// only on this device, so a client cannot roll for itself even if it wants
/// to — it can only ask.
class LudoHostScreen extends StatefulWidget {
  final HostSession session;
  final int seed;

  const LudoHostScreen({super.key, required this.session, required this.seed});

  static const gameId = 'ludo';

  @override
  State<LudoHostScreen> createState() => _LudoHostScreenState();
}

class _LudoHostScreenState extends State<LudoHostScreen> {
  late final HostedGame<LudoState, LudoMove, LudoView> _game;

  @override
  void initState() {
    super.initState();

    _game = HostedGame(
      widget.session,
      LudoController(
        setup: GameSetup(players: widget.session.players, seed: widget.seed),
      ),
      gameId: LudoHostScreen.gameId,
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
        title: const Text('Ludo'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(child: Text('Host')),
          ),
        ],
      ),
      body: SafeArea(
        child: LudoTable(
          // The whole board, which in Ludo everybody is entitled to see.
          // What this widget never touches is the seed and the roll counter —
          // the two numbers that would let anybody read the dice for the rest
          // of the game.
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
