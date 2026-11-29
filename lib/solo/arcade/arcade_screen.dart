import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme.dart';
import '../solo_widgets.dart';
import 'arcade_logic.dart';

/// Runs any [ArcadeGame]: the clock, the start and restart buttons, the
/// controls and the drawing.
class ArcadeScreen extends StatefulWidget {
  final String id;
  final Color accent;
  const ArcadeScreen({super.key, required this.id, required this.accent});

  @override
  State<ArcadeScreen> createState() => _ArcadeScreenState();
}

class _ArcadeScreenState extends State<ArcadeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late ArcadeGame _game = _create();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  bool _running = false;
  int _best = 0;

  ArcadeGame _create() => switch (widget.id) {
    'snake' => SnakeGame(),
    'tetris' => TetrisGame(),
    'tapper' => TapperGame(),
    'breakout' => BreakoutGame(),
    'dino' => DinoGame(),
    'pong' => PongGame(),
    'simon' => SimonGame(),
    _ => WhackGame(),
  };

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
    _loadBest();
  }

  String get _bestKey => 'solo_best_${widget.id}';

  Future<void> _loadBest() async {
    final preferences = await SharedPreferences.getInstance();
    final saved = preferences.getInt(_bestKey) ?? 0;
    if (mounted && saved > _best) setState(() => _best = saved);
  }

  Future<void> _saveBest() async {
    final preferences = await SharedPreferences.getInstance();
    if (_best > (preferences.getInt(_bestKey) ?? 0)) {
      await preferences.setInt(_bestKey, _best);
    }
  }

  @override
  void dispose() {
    // Leaving mid-game still keeps the score.
    _saveBest();
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  // Leaving the app pauses the game rather than losing it.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _running) {
      setState(_stop);
    }
  }

  void _tick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    setState(() {
      // Capped so a stalled frame cannot teleport anything.
      _game.update(dt.clamp(0.0, 0.05));
      if (_game.score > _best) _best = _game.score;
      if (_game.over) _stop();
    });
  }

  void _start() {
    if (_running) return;
    setState(() {
      if (_game.over) _game = _create();
      _running = true;
      _last = Duration.zero;
    });
    _ticker.start();
  }

  void _stop() {
    _running = false;
    _ticker.stop();
    _saveBest();
  }

  void _restart() => setState(() {
    _stop();
    _game = _create();
  });

  void _input(VoidCallback action) {
    if (_running) setState(action);
  }

  String get _help => switch (widget.id) {
    'snake' => 'Swipe to steer. Eat, grow, do not crash.',
    'tetris' => 'Tap the board to rotate. Fill rows to clear them.',
    'tapper' => 'Tap to flap through the gaps.',
    'breakout' => 'Tap to serve. Drag to move the paddle.',
    'dino' => 'Tap to jump the cacti.',
    'pong' => 'Drag to move. First to ${PongGame.target} wins.',
    'simon' => 'Watch the pattern, then tap it back.',
    _ => 'Tap the bolts. Bombs cost three points.',
  };

  String get _status {
    final game = _game;
    if (game.over) {
      if (game is PongGame) {
        return game.score > game.aiScore ? 'You win!' : 'AI wins';
      }
      return 'Game over';
    }
    if (!_running) return _help;
    return switch (game) {
      BreakoutGame() => 'Lives ${game.lives}  ·  Level ${game.level}',
      WhackGame() => '${game.remaining.ceil()} seconds left',
      SimonGame() => game.listening ? 'Your turn' : 'Watch…',
      TetrisGame() => 'Lines ${game.lines}',
      _ => _help,
    };
  }

  String get _score {
    final game = _game;
    return game is PongGame
        ? '${game.score} - ${game.aiScore}'
        : '${game.score}';
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SoloHeader(message: _status, score: _score, onRestart: _restart),
      const SizedBox(height: 10),
      Expanded(child: Center(child: _play())),
      if (widget.id == 'tetris') _tetrisControls(),
      if (widget.id == 'snake') _snakeControls(),
      const SizedBox(height: 8),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('BEST  $_best', style: Theme.of(context).textTheme.titleMedium),
          FilledButton(
            onPressed: _running ? () => setState(_stop) : _start,
            style: FilledButton.styleFrom(minimumSize: const Size(160, 48)),
            child: Text(
              _running
                  ? 'PAUSE'
                  : _game.over
                  ? 'PLAY AGAIN'
                  : 'START',
            ),
          ),
        ],
      ),
    ],
  );

  Widget _play() {
    final game = _game;
    if (game is WhackGame) return _whack(game);
    if (game is SimonGame) return _simon(game);

    final aspect = switch (game) {
      TetrisGame() => TetrisGame.width / TetrisGame.height,
      DinoGame() => 1.5,
      SnakeGame() => 1.0,
      _ => 0.75,
    };
    return AspectRatio(
      aspectRatio: aspect,
      child: LayoutBuilder(
        builder: (context, box) {
          void drag(Offset at) {
            final x = at.dx / box.maxWidth;
            if (game is BreakoutGame) _input(() => game.movePaddle(x));
            if (game is PongGame) _input(() => game.movePaddle(x));
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            // Jumps and flaps fire the instant a finger lands.
            onTapDown: (_) {
              if (game is TapperGame) _input(game.flap);
              if (game is DinoGame) _input(game.jump);
            },
            onTapUp: (d) {
              drag(d.localPosition);
              if (game is BreakoutGame) _input(game.serve);
              if (game is TetrisGame) _input(game.rotate);
            },
            onPanUpdate: (d) {
              drag(d.localPosition);
              if (game is SnakeGame) {
                final move = d.delta;
                if (move.distance < 2) return;
                _input(() {
                  move.dx.abs() > move.dy.abs()
                      ? game.turn(move.dx.sign.toInt(), 0)
                      : game.turn(0, move.dy.sign.toInt());
                });
              }
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CustomPaint(
                size: Size(box.maxWidth, box.maxHeight),
                painter: _ArcadePainter(game, widget.accent),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _button(IconData icon, String tip, VoidCallback action) =>
      IconButton.filledTonal(
        tooltip: tip,
        iconSize: 30,
        onPressed: () => _input(action),
        icon: Icon(icon),
      );

  Widget _tetrisControls() {
    final game = _game as TetrisGame;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _button(Icons.arrow_left_rounded, 'Move left', game.left),
        _button(Icons.rotate_right_rounded, 'Rotate', game.rotate),
        _button(Icons.arrow_drop_down_rounded, 'Soft drop', game.softDrop),
        _button(Icons.keyboard_double_arrow_down, 'Hard drop', game.hardDrop),
        _button(Icons.arrow_right_rounded, 'Move right', game.right),
      ],
    );
  }

  Widget _snakeControls() {
    final game = _game as SnakeGame;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _button(Icons.arrow_left_rounded, 'Left', () => game.turn(-1, 0)),
        _button(Icons.arrow_drop_up_rounded, 'Up', () => game.turn(0, -1)),
        _button(Icons.arrow_drop_down_rounded, 'Down', () => game.turn(0, 1)),
        _button(Icons.arrow_right_rounded, 'Right', () => game.turn(1, 0)),
      ],
    );
  }

  Widget _whack(WhackGame game) => AspectRatio(
    aspectRatio: 1,
    child: GridView.count(
      crossAxisCount: 3,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var i = 0; i < WhackGame.holes; i++)
          GestureDetector(
            onTapDown: (_) => _input(() => game.hit(i)),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              decoration: BoxDecoration(
                color: !game.moles.containsKey(i)
                    ? AppTheme.panelLight
                    : game.bombs.contains(i)
                    ? AppTheme.ctaFill
                    : widget.accent,
                borderRadius: BorderRadius.circular(18),
              ),
              child: game.moles.containsKey(i)
                  ? Icon(
                      game.bombs.contains(i)
                          ? Icons.dangerous_rounded
                          : Icons.bolt_rounded,
                      size: 46,
                      color: AppTheme.night,
                    )
                  : null,
            ),
          ),
      ],
    ),
  );

  Widget _simon(SimonGame game) {
    const colours = [
      Color(0xFF63A022),
      Color(0xFFE24B4A),
      Color(0xFFEF9F27),
      Color(0xFF378ADD),
    ];
    return AspectRatio(
      aspectRatio: 1,
      child: GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var i = 0; i < 4; i++)
            Semantics(
              button: true,
              label: const ['Green', 'Red', 'Yellow', 'Blue'][i],
              child: GestureDetector(
                onTapDown: (_) => _input(() => game.press(i)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 80),
                  decoration: BoxDecoration(
                    color: colours[i].withValues(
                      alpha: game.lit == i ? 1 : .35,
                    ),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: game.lit == i ? Colors.white : colours[i],
                      width: game.lit == i ? 5 : 2,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ArcadePainter extends CustomPainter {
  final ArcadeGame game;
  final Color accent;
  const _ArcadePainter(this.game, this.accent);

  static const _blockColours = [
    Color(0xFF28C9DD),
    Color(0xFFF5BD2F),
    Color(0xFFAF6FE0),
    Color(0xFF63A022),
    Color(0xFFEF4F3F),
    Color(0xFF378ADD),
    Color(0xFFEF9F27),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppTheme.panelLight);
    final w = size.width, h = size.height;
    final main = Paint()..color = accent;
    final light = Paint()..color = AppTheme.ink;
    final danger = Paint()..color = AppTheme.ctaFill;

    void block(double x, double y, double unit, Paint paint) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x * unit, y * unit, unit, unit).deflate(1),
            Radius.circular(unit * .2),
          ),
          paint,
        );

    // A rectangle given as fractions of the field.
    void rect(double x, double y, double wide, double tall, Paint paint) =>
        canvas.drawRect(Rect.fromLTWH(x * w, y * h, wide * w, tall * h), paint);

    switch (game) {
      case final SnakeGame g:
        final unit = w / SnakeGame.side;
        block(g.food.x.toDouble(), g.food.y.toDouble(), unit, danger);
        for (var i = 0; i < g.body.length; i++) {
          final part = g.body[i];
          block(
            part.x.toDouble(),
            part.y.toDouble(),
            unit,
            i == 0 ? light : main,
          );
        }
      case final TetrisGame g:
        final unit = w / TetrisGame.width;
        for (var i = 0; i < g.cells.length; i++) {
          if (g.cells[i] == 0) continue;
          block(
            (i % TetrisGame.width).toDouble(),
            (i ~/ TetrisGame.width).toDouble(),
            unit,
            Paint()..color = _blockColours[g.cells[i] - 1],
          );
        }
        if (g.over) return;
        for (final b in g.blocks) {
          block(
            (g.x + b.$1).toDouble(),
            (g.y + b.$2).toDouble(),
            unit,
            Paint()..color = _blockColours[g.kind],
          );
        }
      case final TapperGame g:
        for (final gate in g.gates) {
          final top = gate.gapY - TapperGame.gap / 2;
          final bottom = gate.gapY + TapperGame.gap / 2;
          rect(gate.x, 0, TapperGame.gateWidth, top, main);
          rect(gate.x, bottom, TapperGame.gateWidth, 1 - bottom, main);
        }
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(TapperGame.birdX * w, g.y * h),
            width: TapperGame.radius * 2 * w,
            height: TapperGame.radius * 2 * h,
          ),
          light,
        );
      case final DinoGame g:
        // Heights are fractions of the width, to keep jumps in proportion.
        const ground = .82;
        rect(0, ground, 1, .008, light);
        final floor = ground * h;
        for (final c in g.cacti) {
          canvas.drawRect(
            Rect.fromLTWH(
              c.x * w,
              floor - c.height * w,
              c.width * w,
              c.height * w,
            ),
            main,
          );
        }
        final body = Rect.fromLTWH(
          DinoGame.dinoX * w,
          floor - (g.height + .09) * w,
          DinoGame.dinoWidth * w,
          .09 * w,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(body, const Radius.circular(6)),
          g.over ? danger : light,
        );
        canvas.drawCircle(
          body.topRight + Offset(-.018 * w, .022 * w),
          .008 * w,
          Paint()..color = AppTheme.night,
        );
      case final BreakoutGame g:
        for (final i in g.bricks) {
          final row = i ~/ BreakoutGame.columns;
          canvas.drawRect(
            Rect.fromLTWH(
              (i % BreakoutGame.columns) / BreakoutGame.columns * w,
              (BreakoutGame.brickTop + row * BreakoutGame.brickHeight) * h,
              w / BreakoutGame.columns,
              BreakoutGame.brickHeight * h,
            ).deflate(1.5),
            Paint()..color = _blockColours[row],
          );
        }
        rect(
          g.paddleX - BreakoutGame.paddleHalf,
          BreakoutGame.paddleY,
          BreakoutGame.paddleHalf * 2,
          .018,
          main,
        );
        _ball(canvas, size, g.ball, light);
      case final PongGame g:
        for (var x = 0.02; x < 1; x += .08) {
          rect(x, .498, .04, .004, Paint()..color = Colors.white24);
        }
        rect(
          g.paddleX - PongGame.paddleHalf,
          PongGame.yourY,
          PongGame.paddleHalf * 2,
          .018,
          main,
        );
        rect(
          g.aiX - PongGame.paddleHalf,
          PongGame.aiY - .018,
          PongGame.paddleHalf * 2,
          .018,
          danger,
        );
        _ball(canvas, size, g.ball, light);
      default:
        break;
    }
  }

  void _ball(Canvas canvas, Size size, Ball ball, Paint paint) =>
      canvas.drawCircle(
        Offset(ball.x * size.width, ball.y * size.height),
        Ball.radius * size.width,
        paint,
      );

  // The game object is mutated in place, so every frame must repaint.
  @override
  bool shouldRepaint(_ArcadePainter old) => true;
}
