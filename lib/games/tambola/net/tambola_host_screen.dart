import 'package:flutter/material.dart';

import '../../../core/game_setup.dart';
import '../../../core/player.dart';
import '../../../net/host_session.dart';
import '../../../net/hosted_game.dart';
import '../tambola_controller.dart';
import '../tambola_state.dart';
import '../tambola_table.dart';

/// The host's side of a networked Tambola round.
///
/// The sixth game over the radio, and the one tambola was waiting for. Round
/// a single phone it works; with a phone each it is the actual game, because
/// everybody holds their own ticket and nobody can see anybody else's.
///
/// The host is the caller: the bag and every ticket live on this device.
class TambolaHostScreen extends StatefulWidget {
  final HostSession session;
  final int seed;

  const TambolaHostScreen({
    super.key,
    required this.session,
    required this.seed,
  });

  static const gameId = 'tambola';

  @override
  State<TambolaHostScreen> createState() => _TambolaHostScreenState();
}

class _TambolaHostScreenState extends State<TambolaHostScreen> {
  late final HostedGame<TambolaState, TambolaMove, TambolaView> _game;

  @override
  void initState() {
    super.initState();

    _game = HostedGame(
      widget.session,
      TambolaController(
        setup: GameSetup(players: widget.session.players, seed: widget.seed),
      ),
      gameId: TambolaHostScreen.gameId,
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
        title: const Text('Tambola'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(child: Text('Host')),
          ),
        ],
      ),
      body: SafeArea(
        child: TambolaTable(
          // The host's own ticket and the public board, through the same
          // `viewFor` that builds every client's payload. Eleven other
          // tickets and the order of the whole bag are in memory on this
          // device and none of it comes within reach of this widget.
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
