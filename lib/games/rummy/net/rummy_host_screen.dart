import 'package:flutter/material.dart';

import '../../../core/game_setup.dart';
import '../../../core/player.dart';
import '../../../net/host_session.dart';
import '../../../net/hosted_game.dart';
import '../rummy_controller.dart';
import '../rummy_state.dart';
import '../rummy_table.dart';

/// The host's side of a networked Rummy round.
///
/// The third game to go over the radio, and the third to need nothing new to
/// do it. [HostedGame] was written once in Step 9 for a word game; it has now
/// hosted a card game and a rummy hand without a line changing. That is what
/// the generic types were for.
class RummyHostScreen extends StatefulWidget {
  final HostSession session;
  final int seed;

  const RummyHostScreen({super.key, required this.session, required this.seed});

  static const gameId = 'rummy';

  @override
  State<RummyHostScreen> createState() => _RummyHostScreenState();
}

class _RummyHostScreenState extends State<RummyHostScreen> {
  late final HostedGame<RummyState, RummyMove, RummyView> _game;

  @override
  void initState() {
    super.initState();

    _game = HostedGame(
      widget.session,
      RummyController(
        setup: GameSetup(players: widget.session.players, seed: widget.seed),
      ),
      gameId: RummyHostScreen.gameId,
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
        title: const Text('Rummy'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(child: Text('Host')),
          ),
        ],
      ),
      body: SafeArea(
        child: RummyTable(
          // The host's own thirteen, read through the same `viewFor` that
          // builds every client's payload. Five other hands and a hundred-odd
          // cards are in memory on this device and none of them come within
          // reach of this widget.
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
