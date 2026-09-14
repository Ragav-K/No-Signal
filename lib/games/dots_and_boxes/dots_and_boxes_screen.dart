import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../core/player.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import 'dots_and_boxes_controller.dart';
import 'dots_and_boxes_engine.dart';
import 'dots_and_boxes_state.dart';

/// Dots and Boxes on one phone.
///
/// Face up, like Ludo — every line drawn is visible to the whole table, so
/// there's no handover gate. The phone sits in the middle and whoever's turn
/// it is reaches over and taps a gap between two dots.
class DotsAndBoxesScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const DotsAndBoxesScreen({super.key, required this.args});

  @override
  State<DotsAndBoxesScreen> createState() => _DotsAndBoxesScreenState();
}

class _DotsAndBoxesScreenState extends State<DotsAndBoxesScreen> {
  late DotsAndBoxesController _game;
  bool _scoresApplied = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _game = DotsAndBoxesController(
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

  void _submit(DotsAndBoxesMove move) {
    final ok = _game.submit(move);
    _notice = ok ? null : _game.lastRejection;
    if (!ok) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final current = _game.currentPlayer;
    final view = _game.viewFor(current);
    final playerColours = _colourMap(context, view.playerOrder);

    return PopScope(
      canPop: _game.isFinished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Dots and Boxes'),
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
              _Scoreboard(
                view: view,
                nameOf: (id) => _game.playerById(id).name,
                colourOf: (id) => playerColours[id]!,
              ),
              if (_notice != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    _notice!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: _DotsAndBoxesBoard(
                        view: view,
                        colourOf: (id) => playerColours[id]!,
                        onDrawH: view.yourTurn && !_game.isFinished
                            ? (e) =>
                                  _submit(DrawHEdge(playerId: current, edge: e))
                            : null,
                        onDrawV: view.yourTurn && !_game.isFinished
                            ? (e) =>
                                  _submit(DrawVEdge(playerId: current, edge: e))
                            : null,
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
                        _game.winnerId == null
                            ? "It's a draw!"
                            : '${_game.playerById(_game.winnerId!).name} wins!',
                        style: Theme.of(context).textTheme.titleLarge,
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
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Text(
                    view.yourTurn
                        ? "${_game.playerById(current).name}'s turn"
                        : 'Waiting…',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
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

/// A fixed, readable palette — up to four players, most-saturated colours
/// first so two- and three-player games look as vivid as a full table.
const _kPlayerColours = [
  Color(0xFFEF5350),
  Color(0xFF42A5F5),
  Color(0xFFFFCA28),
  Color(0xFF66BB6A),
];

Map<PlayerId, Color> _colourMap(BuildContext context, List<PlayerId> order) {
  return {
    for (var i = 0; i < order.length; i++)
      order[i]: _kPlayerColours[i % _kPlayerColours.length],
  };
}

class _Scoreboard extends StatelessWidget {
  final DotsAndBoxesView view;
  final String Function(PlayerId) nameOf;
  final Color Function(PlayerId) colourOf;

  const _Scoreboard({
    required this.view,
    required this.nameOf,
    required this.colourOf,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          for (final id in view.playerOrder)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 14,
                  height: 14,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: BoxDecoration(
                    color: colourOf(id),
                    shape: BoxShape.circle,
                    border: id == view.currentPlayer
                        ? Border.all(
                            color: theme.colorScheme.onSurface,
                            width: 2,
                          )
                        : null,
                  ),
                ),
                Text(
                  '${nameOf(id)}: ${view.boxCounts[id] ?? 0}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: id == view.currentPlayer
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The grid itself: dots, drawn lines, claimed boxes, and the tap targets
/// for undrawn lines.
///
/// A single [CustomPaint] draws everything (cheap and exact for a grid of
/// dots and lines); a transparent [GestureDetector] over the top turns a tap
/// into the nearest undrawn edge, so the hit-test logic and the drawing logic
/// share one geometry instead of two that could drift apart.
class _DotsAndBoxesBoard extends StatelessWidget {
  final DotsAndBoxesView view;
  final Color Function(PlayerId) colourOf;
  final void Function(HEdge)? onDrawH;
  final void Function(VEdge)? onDrawV;

  const _DotsAndBoxesBoard({
    required this.view,
    required this.colourOf,
    required this.onDrawH,
    required this.onDrawV,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest.shortestSide;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => _handleTap(details.localPosition, size),
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _BoardPainter(
                view: view,
                colourOf: colourOf,
                dotColour: theme.colorScheme.onSurface,
                undrawnColour: theme.colorScheme.outlineVariant,
              ),
            ),
          ),
        );
      },
    );
  }

  void _handleTap(Offset local, double size) {
    final cell = size / kBoxesPerSide;

    // Snap the tap to the nearest grid intersection, then decide whether it
    // fell closer to a horizontal or vertical segment leading off that dot.
    final gx = local.dx / cell;
    final gy = local.dy / cell;
    final nearRow = gy.round();
    final nearCol = gx.round();
    final fracY = (gy - nearRow).abs();
    final fracX = (gx - nearCol).abs();

    // Distance (in grid units) from the tap to the two nearest candidate
    // edges: the horizontal one running through this row, and the vertical
    // one running through this column.
    const threshold = 0.35;

    HEdge? hCandidate;
    if (fracY < threshold &&
        nearRow >= 0 &&
        nearRow < kDots &&
        gx >= 0 &&
        gx <= kBoxesPerSide) {
      final col = gx.floor().clamp(0, kBoxesPerSide - 1);
      hCandidate = HEdge(nearRow, col);
    }

    VEdge? vCandidate;
    if (fracX < threshold &&
        nearCol >= 0 &&
        nearCol < kDots &&
        gy >= 0 &&
        gy <= kBoxesPerSide) {
      final row = gy.floor().clamp(0, kBoxesPerSide - 1);
      vCandidate = VEdge(row, nearCol);
    }

    // If both are plausible, take whichever the tap is actually closer to.
    if (hCandidate != null && vCandidate != null) {
      if (fracY <= fracX) {
        vCandidate = null;
      } else {
        hCandidate = null;
      }
    }

    if (hCandidate != null && !view.hEdges.containsKey(hCandidate.key)) {
      onDrawH?.call(hCandidate);
    } else if (vCandidate != null &&
        !view.vEdges.containsKey(vCandidate.key)) {
      onDrawV?.call(vCandidate);
    }
  }
}

class _BoardPainter extends CustomPainter {
  final DotsAndBoxesView view;
  final Color Function(PlayerId) colourOf;
  final Color dotColour;
  final Color undrawnColour;

  _BoardPainter({
    required this.view,
    required this.colourOf,
    required this.dotColour,
    required this.undrawnColour,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / kBoxesPerSide;

    Offset dot(int row, int col) => Offset(col * cell, row * cell);

    // Claimed boxes first, so the lines and dots sit on top.
    for (final box in allBoxes) {
      final owner = view.boxOwners['${box.row}_${box.col}'];
      if (owner == null) continue;
      final rect = Rect.fromPoints(
        dot(box.row, box.col),
        dot(box.row + 1, box.col + 1),
      );
      final paint = Paint()..color = colourOf(owner).withValues(alpha: 0.35);
      canvas.drawRect(rect, paint);
    }

    // Horizontal edges.
    for (var row = 0; row < kDots; row++) {
      for (var col = 0; col < kBoxesPerSide; col++) {
        final key = HEdge(row, col).key;
        final owner = view.hEdges[key];
        final paint = Paint()
          ..strokeWidth = owner == null ? 3 : 6
          ..strokeCap = StrokeCap.round
          ..color = owner == null ? undrawnColour : colourOf(owner);
        canvas.drawLine(dot(row, col), dot(row, col + 1), paint);
      }
    }

    // Vertical edges.
    for (var row = 0; row < kBoxesPerSide; row++) {
      for (var col = 0; col < kDots; col++) {
        final key = VEdge(row, col).key;
        final owner = view.vEdges[key];
        final paint = Paint()
          ..strokeWidth = owner == null ? 3 : 6
          ..strokeCap = StrokeCap.round
          ..color = owner == null ? undrawnColour : colourOf(owner);
        canvas.drawLine(dot(row, col), dot(row + 1, col), paint);
      }
    }

    // Dots on top of everything.
    final dotPaint = Paint()..color = dotColour;
    for (var row = 0; row < kDots; row++) {
      for (var col = 0; col < kDots; col++) {
        canvas.drawCircle(dot(row, col), 5, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BoardPainter oldDelegate) =>
      oldDelegate.view.hEdges.length != view.hEdges.length ||
      oldDelegate.view.vEdges.length != view.vEdges.length ||
      oldDelegate.view.boxOwners.length != view.boxOwners.length;
}
