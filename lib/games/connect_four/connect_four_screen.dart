import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/arcade_game_chrome.dart';
import '../../shell/widgets/round_scores.dart';
import '../../theme.dart';
import 'connect_four_controller.dart';
import 'connect_four_state.dart';

/// Connect Four on one phone.
///
/// No handover gate, same reasoning as Ludo: the grid is face up, both
/// players can see every disc that has ever been dropped, so the phone lays
/// flat on the table and whoever's turn it is taps their column.
class ConnectFourScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const ConnectFourScreen({super.key, required this.args});

  @override
  State<ConnectFourScreen> createState() => _ConnectFourScreenState();
}

class _ConnectFourScreenState extends State<ConnectFourScreen> {
  late ConnectFourController _game;
  bool _scoresApplied = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _game = ConnectFourController(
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

  void _drop(int column) {
    final ok = _game.submit(
      DropDisc(playerId: _game.currentPlayer, column: column),
    );
    setState(() => _notice = ok ? null : _game.lastRejection);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final view = _game.viewFor(_game.currentPlayer);

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: ArcadeGameScaffold(
        title: 'Connect Four',
        onClose: _game.isFinished ? () => Navigator.pop(context) : _confirmQuit,
        child: Column(
          children: [
            _TurnBanner(view: view, nameOf: (id) => _game.playerById(id).name),
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 6,
                ),
                child: Text(
                  _notice!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: _Board(
                    view: view,
                    onDrop: _game.isFinished ? null : _drop,
                  ),
                ),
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

/// Whose turn it is, or the outcome once the round is over.
class _TurnBanner extends StatelessWidget {
  final ConnectFourView view;
  final String Function(PlayerId) nameOf;

  const _TurnBanner({required this.view, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final String text;
    if (view.winnerId != null) {
      text = '${nameOf(view.winnerId!)} connects four!';
    } else if (view.isDraw) {
      text = 'The board is full — a draw.';
    } else {
      text = "${nameOf(view.currentPlayer)}'s turn";
    }

    final colour = view.winnerId != null
        ? _discColour(view.colours[view.winnerId]!)
        : view.isDraw
        ? theme.colorScheme.onSurfaceVariant
        : _discColour(view.colours[view.currentPlayer]!);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
      child: Center(
        child: ArcadeStatusPill(
          label: text.toUpperCase(),
          color: colour,
          icon: view.isDraw ? Icons.handshake_outlined : Icons.circle,
        ),
      ),
    );
  }
}

/// The 7x6 grid. Tapping anywhere in a column drops into it.
class _Board extends StatelessWidget {
  final ConnectFourView view;
  final void Function(int column)? onDrop;

  const _Board({required this.view, required this.onDrop});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AspectRatio(
      aspectRatio: kColumns / kRows,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF168FD1), Color(0xFF06446F)],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.ink, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.55),
                  offset: const Offset(5, 7),
                  blurRadius: 0,
                ),
              ],
            ),
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                for (var col = 0; col < kColumns; col++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onDrop == null ? null : () => onDrop!(col),
                      child: Column(
                        // Row 0 is the bottom of the board, so draw the
                        // column top-to-bottom by walking rows downward.
                        children: [
                          for (var row = kRows - 1; row >= 0; row--)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: _Disc(
                                  disc: view.cellAt(col, row),
                                  highlighted: view.winningLine.contains((
                                    col,
                                    row,
                                  )),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  final ConnectFourDisc? disc;
  final bool highlighted;

  const _Disc({required this.disc, required this.highlighted});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: disc == null
              ? AppTheme.night.withOpacity(0.86)
              : _discColour(disc!),
          boxShadow: [
            if (disc == null)
              BoxShadow(
                color: Colors.black.withOpacity(0.85),
                offset: const Offset(3, 4),
                blurRadius: 0,
                spreadRadius: -1,
              )
            else
              BoxShadow(
                color: Colors.black.withOpacity(0.34),
                offset: const Offset(2, 3),
                blurRadius: 0,
              ),
          ],
          border: highlighted
              ? Border.all(color: AppTheme.lime, width: 3)
              : null,
        ),
      ),
    );
  }
}

Color _discColour(ConnectFourDisc disc) => switch (disc) {
  ConnectFourDisc.red => const Color(0xFFE53E3E),
  ConnectFourDisc.yellow => const Color(0xFFF6C445),
};
