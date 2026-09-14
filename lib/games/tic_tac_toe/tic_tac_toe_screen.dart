import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'tic_tac_toe_controller.dart';
import 'tic_tac_toe_state.dart';

/// Tic-Tac-Toe on one phone.
///
/// No handover gate, same reasoning as Ludo: the board is face up. Both
/// players can see it the whole time, so the phone just sits between them and
/// whoever's turn it is taps a cell.
class TicTacToeScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const TicTacToeScreen({super.key, required this.args});

  @override
  State<TicTacToeScreen> createState() => _TicTacToeScreenState();
}

class _TicTacToeScreenState extends State<TicTacToeScreen> {
  late TicTacToeController _game;
  bool _scoresApplied = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _game = TicTacToeController(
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

  void _tap(int cellIndex) {
    final view = _game.viewFor(_game.currentPlayer);
    if (!view.yourTurn || view.isFinished) return;
    final ok = _game.submit(
      PlaceMark(playerId: _game.currentPlayer, cellIndex: cellIndex),
    );
    setState(() => _notice = ok ? null : _game.lastRejection);
  }

  @override
  Widget build(BuildContext context) {
    final view = _game.viewFor(_game.currentPlayer);
    final theme = Theme.of(context);

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Tic-Tac-Toe'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _game.isFinished
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _StatusBanner(view: view, nameOf: (id) => _game.playerById(id).name),
                const SizedBox(height: 20),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: _Board(
                        view: view,
                        onTap: _tap,
                        nameOf: (id) => _game.playerById(id).name,
                      ),
                    ),
                  ),
                ),
                if (_notice != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _notice!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                if (_game.isFinished) ...[
                  const SizedBox(height: 20),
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
              ],
            ),
          ),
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

/// "X's turn" / "Priya wins!" / "It's a draw" above the board.
class _StatusBanner extends StatelessWidget {
  final TicTacToeView view;
  final String Function(String) nameOf;

  const _StatusBanner({required this.view, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final String text;
    if (view.winnerId != null) {
      text = '${nameOf(view.winnerId!)} wins!';
    } else if (view.isDraw) {
      text = "It's a draw";
    } else {
      text = "${nameOf(view.currentPlayer)}'s turn (${view.marks[view.currentPlayer]!.label})";
    }

    return Text(
      text,
      style: theme.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      textAlign: TextAlign.center,
    );
  }
}

/// The 3x3 grid of tappable cells.
class _Board extends StatelessWidget {
  final TicTacToeView view;
  final void Function(int) onTap;
  final String Function(String) nameOf;

  const _Board({required this.view, required this.onTap, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      itemCount: kBoardSize,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemBuilder: (context, index) {
        final occupant = view.cells[index];
        final mark = occupant != null ? view.marks[occupant] : null;
        final isWinning = view.winningLine.contains(index);

        final Color background;
        if (isWinning) {
          background = theme.colorScheme.primaryContainer;
        } else {
          background = theme.colorScheme.surfaceContainerHighest;
        }

        return Material(
          color: background,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: occupant == null && !view.isFinished
                ? () => onTap(index)
                : null,
            child: Center(
              child: Text(
                mark?.label ?? '',
                style: theme.textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: isWinning
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
