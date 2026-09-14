import 'package:flutter/material.dart';

import '../../../core/game_setup.dart';
import '../../../core/player.dart';
import '../../../net/host_session.dart';
import '../../../net/hosted_game.dart';
import '../uno_controller.dart';
import '../uno_state.dart';
import '../uno_table.dart';

/// The host's side of a networked UNO round.
///
/// Compare this against `ImposterHostScreen`: it is the same file with the
/// types swapped. [HostedGame] was written once in Step 9 and hosts UNO with
/// no changes at all — no card-specific plumbing, no special casing for the
/// deck. Step 10 wrote an engine and a table, not a network layer.
class UnoHostScreen extends StatefulWidget {
  final HostSession session;
  final int seed;

  const UnoHostScreen({super.key, required this.session, required this.seed});

  static const gameId = 'uno';

  @override
  State<UnoHostScreen> createState() => _UnoHostScreenState();
}

class _UnoHostScreenState extends State<UnoHostScreen> {
  late final HostedGame<UnoState, UnoMove, UnoView> _game;

  @override
  void initState() {
    super.initState();

    _game = HostedGame(
      widget.session,
      UnoController(
        setup: GameSetup(players: widget.session.players, seed: widget.seed),
      ),
      gameId: UnoHostScreen.gameId,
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
        title: const Text('UNO'),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(child: Text('Host')),
          ),
        ],
      ),
      body: SafeArea(
        child: UnoTable(
          // The host's own hand, read through the same `viewFor` that builds
          // every client's payload. The deck and the other three hands are in
          // memory on this device and never come within reach of this widget.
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
