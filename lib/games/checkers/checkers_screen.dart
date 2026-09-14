import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'checkers_controller.dart';
import 'checkers_state.dart';

/// Checkers on one phone.
///
/// Like Ludo, no handover gate: a checkers board is face up, both players
/// watch every move, and the phone just sits between them.
class CheckersScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const CheckersScreen({super.key, required this.args});

  @override
  State<CheckersScreen> createState() => _CheckersScreenState();
}

class _CheckersScreenState extends State<CheckersScreen> {
  late CheckersController _game;
  bool _scoresApplied = false;
  String? _notice;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _game = CheckersController(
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

  void _submit(MovePiece move) {
    final ok = _game.submit(move);
    setState(() {
      _notice = ok ? null : _game.lastRejection;
      _selected = null;
    });
  }

  void _onTapCell(int cell, CheckersView view) {
    if (!view.yourTurn || _game.isFinished) return;

    // Tapping a legal destination of the currently-selected piece moves it.
    if (_selected != null && (view.legalMoves[_selected] ?? const []).contains(cell)) {
      _submit(
        MovePiece(
          playerId: _game.currentPlayer,
          fromCell: _selected!,
          toCell: cell,
        ),
      );
      return;
    }

    // Otherwise, selecting a different one of your own pickable pieces.
    if (view.legalMoves.containsKey(cell)) {
      setState(() {
        _selected = cell;
        _notice = null;
      });
    } else {
      setState(() => _selected = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _game.currentPlayer;
    final view = _game.viewFor(current);
    final theme = Theme.of(context);

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Checkers'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _game.isFinished
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: _TurnBanner(
                  view: view,
                  nameOf: (id) => _game.playerById(id).name,
                  notice: _notice,
                ),
              ),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: _CheckersBoard(
                        view: view,
                        selected: _selected,
                        onTapCell: (cell) => _onTapCell(cell, view),
                      ),
                    ),
                  ),
                ),
              ),
              if (_game.isFinished)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    children: [
                      Text(
                        '${_game.playerById(_game.winnerId!).name} wins!',
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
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

class _TurnBanner extends StatelessWidget {
  final CheckersView view;
  final String Function(PlayerId) nameOf;
  final String? notice;

  const _TurnBanner({required this.view, required this.nameOf, this.notice});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (view.winnerId != null) return const SizedBox.shrink();

    return Column(
      children: [
        Text(
          "${nameOf(view.currentPlayer)}'s turn (${view.sides[view.currentPlayer]!.label})",
          style: theme.textTheme.titleMedium,
        ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              notice!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }
}

class _CheckersBoard extends StatelessWidget {
  final CheckersView view;
  final int? selected;
  final ValueChanged<int> onTapCell;

  const _CheckersBoard({
    required this.view,
    required this.selected,
    required this.onTapCell,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final destinations = selected == null
        ? const <int>[]
        : (view.legalMoves[selected] ?? const []);

    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: kBoardSize,
      ),
      itemCount: kSquareCount,
      itemBuilder: (context, cell) {
        final row = rowOf(cell);
        final col = colOf(cell);
        final dark = isDarkSquare(row, col);
        final piece = view.board[cell];
        final isSelected = cell == selected;
        final isDestination = destinations.contains(cell);
        final isPickable = view.legalMoves.containsKey(cell);

        Color squareColor = dark ? const Color(0xFF3A2A1E) : const Color(0xFFE8D3B0);
        if (isSelected) {
          squareColor = scheme.primary.withValues(alpha: 0.55);
        } else if (isDestination) {
          squareColor = scheme.primaryContainer.withValues(alpha: 0.6);
        }

        return GestureDetector(
          onTap: dark ? () => onTapCell(cell) : null,
          child: Container(
            color: squareColor,
            alignment: Alignment.center,
            child: isDestination && piece == null
                ? Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                  )
                : piece == null
                ? null
                : _PieceDot(
                    piece: piece,
                    highlighted: isPickable,
                    scheme: scheme,
                  ),
          ),
        );
      },
    );
  }
}

class _PieceDot extends StatelessWidget {
  final CheckerPiece piece;
  final bool highlighted;
  final ColorScheme scheme;

  const _PieceDot({
    required this.piece,
    required this.highlighted,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    final base = piece.side == CheckerSide.dark
        ? const Color(0xFF1B1B1F)
        : const Color(0xFFF4F1E8);
    final fg = piece.side == CheckerSide.dark ? Colors.white70 : Colors.black87;

    return FractionallySizedBox(
      widthFactor: 0.78,
      heightFactor: 0.78,
      child: Container(
        decoration: BoxDecoration(
          color: base,
          shape: BoxShape.circle,
          border: Border.all(
            color: highlighted ? scheme.primary : Colors.black26,
            width: highlighted ? 3 : 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: piece.isKing
            ? Icon(Icons.star, size: 16, color: fg)
            : null,
      ),
    );
  }
}
