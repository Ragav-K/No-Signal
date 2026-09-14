import 'package:flutter/material.dart';

import '../../../core/game_setup.dart';
import '../../../core/player.dart';
import '../../../net/host_session.dart';
import '../../../net/hosted_game.dart';
import '../imposter_controller.dart';
import '../imposter_state.dart';
import 'imposter_play_screen.dart';

/// The host's side of a networked Imposter round.
///
/// Almost nothing happens here. [HostedGame] owns the wiring and
/// [ImposterPlayScreen] owns the pixels; this exists to hold the two together
/// and to make the point that the host is running the game *and playing it*
/// through exactly the same objects everybody else uses.
class ImposterHostScreen extends StatefulWidget {
  final HostSession session;
  final int seed;
  final String? categoryId;
  final String? difficulty;

  const ImposterHostScreen({
    super.key,
    required this.session,
    required this.seed,
    this.categoryId,
    this.difficulty,
  });

  static const gameId = 'imposter';

  @override
  State<ImposterHostScreen> createState() => _ImposterHostScreenState();
}

class _ImposterHostScreenState extends State<ImposterHostScreen> {
  late final HostedGame<ImposterState, ImposterMove, ImposterView> _game;

  @override
  void initState() {
    super.initState();

    _game = HostedGame(
      widget.session,
      ImposterController(
        setup: GameSetup(
          // The roster is the seating plan, host included. Rule #4 again:
          // the host is simply the first player in the list.
          players: widget.session.players,
          seed: widget.seed,
          categoryId: widget.categoryId,
          difficulty: widget.difficulty,
        ),
      ),
      gameId: ImposterHostScreen.gameId,
    );

    _game.addListener(_onChanged);

    // Deal after the first frame so the announcement doesn't race the screen.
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
    final me = _game.hostPlayerId;

    return ImposterPlayScreen(
      // The host reads its own filtered view. Not raw state — the same
      // `viewFor` every client's payload is built from.
      view: _game.hostView,
      me: me,
      isHost: true,
      players: _game.players,
      nameOf: (id) => _nameOf(id),
      scores: _game.isComplete ? _game.roundScores : const {},
      notice: _game.lastRejection,
      // The host's move takes the identical path a radio packet takes.
      onMove: _game.submitLocal,
    );
  }

  String _nameOf(PlayerId id) {
    for (final p in _game.players) {
      if (p.id == id) return p.name;
    }
    return 'Player';
  }
}
