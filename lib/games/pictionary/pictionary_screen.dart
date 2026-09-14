import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/hold_to_reveal.dart';
import '../../shell/widgets/player_relay.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/round_timer.dart';
import '../../shell/widgets/vote_panel.dart';
import 'pictionary_controller.dart';
import 'pictionary_state.dart';

/// One continuous pen movement.
class Stroke {
  final List<Offset> points;
  final Color color;
  final double width;

  const Stroke({
    required this.points,
    required this.color,
    required this.width,
  });
}

/// Pictionary: reveal -> draw -> result.
///
/// Strokes are widget state, not engine state — see the note on
/// [PictionaryState]. The rules don't care what the picture looks like, only
/// whether somebody got it.
class PictionaryScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const PictionaryScreen({super.key, required this.args});

  @override
  State<PictionaryScreen> createState() => _PictionaryScreenState();
}

class _PictionaryScreenState extends State<PictionaryScreen> {
  late PictionaryController _game;
  bool _hasPeeked = false;
  bool _scoresApplied = false;
  bool _choosingWinner = false;

  final List<Stroke> _strokes = [];
  Stroke? _current;

  Color _penColour = const Color(0xFFEDEDED);
  double _penWidth = 4;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
  }

  PictionaryController _newGame(int seed) {
    final game = PictionaryController(
      setup: GameSetup(
        players: widget.args.players,
        seed: seed,
        categoryId: widget.args.categoryId,
        difficulty: widget.args.difficulty,
      ),
    );
    game.addListener(_onChanged);
    return game;
  }

  @override
  void dispose() {
    _game.removeListener(_onChanged);
    _game.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pictionary')),
    body: SafeArea(child: _buildPhase()),
  );

  Widget _buildPhase() => switch (_game.phase) {
    PictionaryPhase.reveal => _buildReveal(),
    PictionaryPhase.drawing => _buildDrawing(),
    PictionaryPhase.result => _buildResult(),
  };

  // ---------------------------------------------------------------- reveal

  Widget _buildReveal() {
    final drawer = _game.playerById(_game.drawerId);
    final view = _game.viewFor(drawer.id);

    return PlayerRelay(
      player: drawer,
      subtitle: 'Only ${drawer.name} sees the word.',
      builder: (context, drawer) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: HoldToReveal(
                  hideFrom: HideFrom.everyoneElse,
                  viewerName: drawer.name,
                  onRevealed: () => setState(() => _hasPeeked = true),
                  builder: (context) => Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Draw this',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        view.word!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.displaySmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No letters. No numbers. No talking.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _hasPeeked
                  ? () => _game.submit(const StartDrawing())
                  : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: Text(_hasPeeked ? 'Start drawing' : 'Hold above to see'),
            ),
          ],
        ),
      ),
    );
  }

  // --------------------------------------------------------------- drawing

  Widget _buildDrawing() {
    if (_choosingWinner) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: VotePanel(
          candidates: _game.guessers,
          title: 'Who shouted it first?',
          confirmLabel: 'They got it',
          onSubmit: (id) {
            setState(() => _choosingWinner = false);
            _game.submit(DeclareGuesser(id));
          },
        ),
      );
    }

    final theme = Theme.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_game.playerById(_game.drawerId).name} is drawing',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              // A compact timer — the big dial would eat the canvas.
              SizedBox(
                height: 44,
                child: FittedBox(
                  child: RoundTimer(
                    duration: const Duration(seconds: 90),
                    showControls: false,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildCanvas()),
        _buildPenBar(),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _game.submit(const GiveUp()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: const Text('Give up'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: () => setState(() => _choosingWinner = true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: const Text('Someone got it!'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCanvas() {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: GestureDetector(
        // Pan rather than tap: a drawing is a continuous gesture, and
        // onPanUpdate gives every intermediate point rather than just the ends.
        onPanStart: (d) => setState(() {
          _current = Stroke(
            points: [d.localPosition],
            color: _penColour,
            width: _penWidth,
          );
        }),
        onPanUpdate: (d) => setState(() {
          final stroke = _current;
          if (stroke == null) return;
          _current = Stroke(
            points: [...stroke.points, d.localPosition],
            color: stroke.color,
            width: stroke.width,
          );
        }),
        onPanEnd: (_) => setState(() {
          if (_current != null) _strokes.add(_current!);
          _current = null;
        }),
        child: CustomPaint(
          painter: _DrawingPainter(strokes: [..._strokes, ?_current]),
          // An empty CustomPaint has no size of its own, so it needs to be
          // told to fill the space or the gesture area collapses to nothing.
          size: Size.infinite,
          child: const SizedBox.expand(),
        ),
      ),
    );
  }

  Widget _buildPenBar() {
    const colours = [
      Color(0xFFEDEDED),
      Color(0xFFFF6B6B),
      Color(0xFF4DABF7),
      Color(0xFF51CF66),
      Color(0xFFFFD43B),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          for (final c in colours)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: GestureDetector(
                onTap: () => setState(() => _penColour = c),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _penColour == c
                          ? Theme.of(context).colorScheme.primary
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
              ),
            ),
          const Spacer(),
          IconButton(
            tooltip: 'Thin',
            onPressed: () => setState(() => _penWidth = 4),
            icon: Icon(
              Icons.edit,
              size: 20,
              color: _penWidth == 4
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
          ),
          IconButton(
            tooltip: 'Thick',
            onPressed: () => setState(() => _penWidth = 12),
            icon: Icon(
              Icons.brush,
              color: _penWidth == 12
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
          ),
          IconButton(
            tooltip: 'Undo',
            onPressed: _strokes.isEmpty
                ? null
                : () => setState(_strokes.removeLast),
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Clear',
            onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- result

  Widget _buildResult() {
    final view = _game.viewFor(_game.aGuesserId);
    final drawer = _game.playerById(_game.drawerId);
    final winner = view.winnerId == null
        ? null
        : _game.playerById(view.winnerId!);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Icon(
            winner != null
                ? Icons.emoji_events_outlined
                : Icons.sentiment_neutral_outlined,
            size: 56,
            color: winner != null
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            winner != null ? '${winner.name} got it' : 'Nobody worked it out',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Text('It was', style: theme.textTheme.labelLarge),
                const SizedBox(height: 8),
                Text(
                  view.revealedWord!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Keep the drawing on screen — half the fun is arguing about it.
          SizedBox(
            height: 220,
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: CustomPaint(
                painter: _DrawingPainter(strokes: _strokes),
                size: Size.infinite,
                child: const SizedBox.expand(),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${drawer.name}\'s masterpiece',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: _game.roundScores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Back to games'),
          ),
        ],
      ),
    );
  }
}

class _DrawingPainter extends CustomPainter {
  final List<Stroke> strokes;

  const _DrawingPainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (stroke.points.length == 1) {
        // A single tap should still leave a dot.
        canvas.drawPoints(PointMode.points, stroke.points, paint);
        continue;
      }

      final path = Path()
        ..moveTo(stroke.points.first.dx, stroke.points.first.dy);
      for (final p in stroke.points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_DrawingPainter old) => true;
}
