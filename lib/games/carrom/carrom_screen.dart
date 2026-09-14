import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../../core/player.dart';
import '../../shell/game_module.dart';
import '../../session/session_controller.dart';

/// Carrom on one phone, passed round the table between shots.
///
/// House rules, simplified from the real game so a party can actually finish
/// one:
///
///  * No fixed coin colour per player — whoever pots a coin on their own shot
///    scores it, white or black alike. Ten points a coin, fifty for the
///    queen. Real carrom's "cover the queen" rule is dropped for the same
///    reason Ludo dropped blocking: it turns a quick game into a standoff.
///  * Potting the striker itself is a foul — the shot's points are kept, but
///    the turn still passes and the striker returns to the baseline.
///  * A shot that pots nothing passes the turn. A shot that pots something
///    goes again, same as real carrom.
///  * All eighteen coins and the queen gone ends the game. Most points wins.
///
/// ## Why this file breaks the engine pattern
///
/// Every other game in this app is a pure `GameEngine`: a deterministic
/// function from `(state, move)` to a new state, replayable and safe to
/// validate speculatively. A striker flick has no honest discrete form — the
/// whole point is where the coins end up after friction and a dozen
/// collisions decide it. Modelling that as a `GameMove` would mean either
/// lying about determinism or shipping a physics engine through `GameEngine`
/// for every other game to carry the weight of. Neither is worth it for one
/// game, so the simulation lives entirely in this widget's state instead:
/// real, but local, and never asked to be replayed or synced.
class CarromScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const CarromScreen({super.key, required this.args});

  @override
  State<CarromScreen> createState() => _CarromScreenState();
}

enum _CoinKind { white, black, queen, striker }

class _Coin {
  Offset pos;
  Offset vel;
  final double radius;
  final _CoinKind kind;
  bool potted;

  _Coin({required this.pos, required this.radius, required this.kind})
    : vel = Offset.zero,
      potted = false;
}

class _CarromScreenState extends State<CarromScreen>
    with SingleTickerProviderStateMixin {
  // Board space is a fixed 1000x1000 square; the painter scales it to
  // whatever the device gives it. Doing physics in a fixed space keeps the
  // simulation identical regardless of screen size.
  static const double _boardSize = 1000;
  static const double _margin = 46;
  static const double _pocketRadius = 34;
  static const double _coinRadius = 17;
  static const double _strikerRadius = 21;
  static const double _baselineY = _boardSize - _margin - 60;

  static const double _friction = 0.985; // velocity multiplier per substep
  static const double _minSpeed = 4.0; // below this, a coin is "stopped"
  static const double _maxPullDistance = 220;
  static const double _powerScale = 6.5;
  static const double _maxSpeed = 1400;
  static const double _restitution = 0.92;

  static final List<Offset> _pockets = [
    const Offset(_margin, _margin),
    const Offset(_boardSize - _margin, _margin),
    const Offset(_margin, _boardSize - _margin),
    const Offset(_boardSize - _margin, _boardSize - _margin),
  ];

  late final List<Player> _players = widget.args.players;
  late final Map<PlayerId, int> _scores = {for (final p in _players) p.id: 0};
  int _turnIndex = 0;

  late final List<_Coin> _coins = _initialCoins();
  late final _Coin _striker = _coins.firstWhere(
    (c) => c.kind == _CoinKind.striker,
  );

  Ticker? _ticker;
  Duration _lastTick = Duration.zero;
  bool _simulating = false;
  final Set<_Coin> _pottedThisShot = {};
  bool _strikerFouledThisShot = false;

  Offset? _dragStart;
  Offset? _dragCurrent;

  bool _finished = false;
  bool _scoresApplied = false;
  String? _notice;

  PlayerId get _currentPlayer => _players[_turnIndex].id;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  List<_Coin> _initialCoins() {
    final coins = <_Coin>[];
    const center = Offset(_boardSize / 2, _boardSize / 2);

    coins.add(_Coin(pos: center, radius: _coinRadius, kind: _CoinKind.queen));

    void ring(int count, double radius, double offsetDeg) {
      for (var i = 0; i < count; i++) {
        final angle = (offsetDeg + i * (360 / count)) * math.pi / 180;
        final pos =
            center + Offset(math.cos(angle), math.sin(angle)) * radius;
        final kind = i.isEven ? _CoinKind.white : _CoinKind.black;
        coins.add(_Coin(pos: pos, radius: _coinRadius, kind: kind));
      }
    }

    ring(6, 62, 0);
    ring(11, 128, 16);

    coins.add(
      _Coin(
        pos: const Offset(_boardSize / 2, _baselineY),
        radius: _strikerRadius,
        kind: _CoinKind.striker,
      ),
    );

    return coins;
  }

  // --- Input --------------------------------------------------------------

  Offset _toBoard(Offset local, Size widgetSize) {
    final scale = _boardSize / math.min(widgetSize.width, widgetSize.height);
    return local * scale;
  }

  void _panStart(DragStartDetails details, Size size) {
    if (_simulating || _finished) return;
    setState(() {
      _dragStart = _toBoard(details.localPosition, size);
      _dragCurrent = _dragStart;
    });
  }

  void _panUpdate(DragUpdateDetails details, Size size) {
    if (_dragStart == null) return;
    setState(() => _dragCurrent = _toBoard(details.localPosition, size));
  }

  void _panEnd(DragEndDetails details) {
    final start = _dragStart;
    final current = _dragCurrent;
    _dragStart = null;
    _dragCurrent = null;
    if (start == null || current == null) return;

    // Pull the finger away from where you want the striker to go — like
    // drawing back a slingshot. Release, and it flies the other way.
    final pull = start - current;
    final distance = math.min(pull.distance, _maxPullDistance);
    if (distance < 12) {
      setState(() {});
      return;
    }

    final direction = pull / pull.distance;
    final speed = math.min(distance * _powerScale, _maxSpeed);

    setState(() {
      _striker.vel = direction * speed;
      _simulating = true;
      _pottedThisShot.clear();
      _strikerFouledThisShot = false;
      _notice = null;
      _lastTick = Duration.zero;
    });
    _ticker!.start();
  }

  // --- Physics --------------------------------------------------------------

  void _onTick(Duration elapsed) {
    var dt = _lastTick == Duration.zero
        ? 1 / 60
        : (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    dt = dt.clamp(0.0, 1 / 30); // guard against a stalled first frame

    const substeps = 4;
    final sub = dt / substeps;
    for (var i = 0; i < substeps; i++) {
      _step(sub);
    }

    final active = _coins.where((c) => !c.potted);
    final stillMoving = active.any((c) => c.vel.distance > _minSpeed);

    setState(() {});

    if (!stillMoving) {
      _ticker!.stop();
      for (final c in active) {
        c.vel = Offset.zero;
      }
      _resolveShot();
    }
  }

  void _step(double dt) {
    final active = _coins.where((c) => !c.potted).toList();

    // Integrate + friction.
    for (final c in active) {
      c.pos += c.vel * dt;
      final decay = math.pow(_friction, dt * 60).toDouble();
      c.vel *= decay;
      if (c.vel.distance < _minSpeed) c.vel = Offset.zero;
    }

    // Pockets — checked before wall bounce so a coin heading into a corner
    // falls in rather than caroms off it.
    for (final c in active) {
      if (c.potted) continue;
      for (final pocket in _pockets) {
        if ((c.pos - pocket).distance < _pocketRadius - c.radius * 0.3) {
          c.potted = true;
          c.vel = Offset.zero;
          _pottedThisShot.add(c);
          break;
        }
      }
    }

    // Walls.
    final lo = _margin;
    final hi = _boardSize - _margin;
    for (final c in active) {
      if (c.potted) continue;
      if (c.pos.dx - c.radius < lo) {
        c.pos = Offset(lo + c.radius, c.pos.dy);
        c.vel = Offset(-c.vel.dx * _restitution, c.vel.dy);
      } else if (c.pos.dx + c.radius > hi) {
        c.pos = Offset(hi - c.radius, c.pos.dy);
        c.vel = Offset(-c.vel.dx * _restitution, c.vel.dy);
      }
      if (c.pos.dy - c.radius < lo) {
        c.pos = Offset(c.pos.dx, lo + c.radius);
        c.vel = Offset(c.vel.dx, -c.vel.dy * _restitution);
      } else if (c.pos.dy + c.radius > hi) {
        c.pos = Offset(c.pos.dx, hi - c.radius);
        c.vel = Offset(c.vel.dx, -c.vel.dy * _restitution);
      }
    }

    // Circle-circle collisions, equal mass.
    final live = active.where((c) => !c.potted).toList();
    for (var i = 0; i < live.length; i++) {
      for (var j = i + 1; j < live.length; j++) {
        _collide(live[i], live[j]);
      }
    }
  }

  void _collide(_Coin a, _Coin b) {
    final delta = a.pos - b.pos;
    final dist = delta.distance;
    final minDist = a.radius + b.radius;
    if (dist == 0 || dist >= minDist) return;

    final normal = delta / dist;
    final overlap = minDist - dist;
    a.pos += normal * (overlap / 2);
    b.pos -= normal * (overlap / 2);

    final relVel = a.vel - b.vel;
    final velAlongNormal = relVel.dx * normal.dx + relVel.dy * normal.dy;
    if (velAlongNormal >= 0) return; // already separating

    final impulse = -(1 + _restitution) * velAlongNormal / 2;
    final impulseVec = normal * impulse;
    a.vel += impulseVec;
    b.vel -= impulseVec;
  }

  // --- Turn resolution ------------------------------------------------------

  void _resolveShot() {
    var gained = 0;
    var pottedAny = false;

    for (final c in _pottedThisShot) {
      if (c.kind == _CoinKind.striker) {
        _strikerFouledThisShot = true;
        continue;
      }
      pottedAny = true;
      gained += c.kind == _CoinKind.queen ? 50 : 10;
    }

    if (gained > 0) {
      _scores[_currentPlayer] = (_scores[_currentPlayer] ?? 0) + gained;
    }

    if (_strikerFouledThisShot) {
      _striker.potted = false;
      _striker.pos = const Offset(_boardSize / 2, _baselineY);
      _striker.vel = Offset.zero;
      _notice = gained > 0
          ? '${_nameOf(_currentPlayer)} potted the striker — foul, but kept'
                ' $gained pts'
          : '${_nameOf(_currentPlayer)} potted the striker — foul';
    } else {
      _notice = pottedAny ? 'Nice shot — go again' : 'No pot — turn passes';
    }

    final remaining = _coins.where(
      (c) => !c.potted && c.kind != _CoinKind.striker,
    );
    if (remaining.isEmpty) {
      _finish();
      return;
    }

    // A foul or a miss passes the turn; a clean pot goes again.
    final goesAgain = pottedAny && !_strikerFouledThisShot;
    if (!goesAgain) {
      _turnIndex = (_turnIndex + 1) % _players.length;
    }

    setState(() => _simulating = false);
  }

  void _finish() {
    setState(() {
      _finished = true;
      _simulating = false;
    });
    if (!_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_scores);
    }
  }

  String _nameOf(PlayerId id) =>
      _players.firstWhere((p) => p.id == id).name;

  PlayerId? get _winner {
    if (_scores.isEmpty) return null;
    var best = _players.first.id;
    for (final p in _players) {
      if ((_scores[p.id] ?? 0) > (_scores[best] ?? 0)) best = p.id;
    }
    return best;
  }

  // --- UI ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Carrom'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _finished
                ? () => Navigator.pop(context)
                : _confirmQuit,
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              _TurnBar(
                players: _players,
                scores: _scores,
                currentPlayer: _currentPlayer,
                finished: _finished,
              ),
              if (_notice != null && !_finished)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Text(
                    _notice!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final size = Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        );
                        return GestureDetector(
                          onPanStart: (d) => _panStart(d, size),
                          onPanUpdate: (d) => _panUpdate(d, size),
                          onPanEnd: _panEnd,
                          child: CustomPaint(
                            size: size,
                            painter: _CarromPainter(
                              coins: _coins,
                              dragStart: _dragStart,
                              dragCurrent: _dragCurrent,
                              scheme: Theme.of(context).colorScheme,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              if (_finished)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    children: [
                      Text(
                        '${_nameOf(_winner!)} wins!',
                        style: Theme.of(context).textTheme.titleLarge,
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
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Text(
                    'Drag back from the striker like a slingshot, then let go.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.white54),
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

class _TurnBar extends StatelessWidget {
  final List<Player> players;
  final Map<PlayerId, int> scores;
  final PlayerId currentPlayer;
  final bool finished;

  const _TurnBar({
    required this.players,
    required this.scores,
    required this.currentPlayer,
    required this.finished,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: [
          for (final p in players)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: !finished && p.id == currentPlayer
                    ? scheme.primary.withValues(alpha: 0.22)
                    : Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: !finished && p.id == currentPlayer
                    ? Border.all(color: scheme.primary, width: 1.5)
                    : null,
              ),
              child: Text(
                '${p.name}: ${scores[p.id] ?? 0}',
                style: TextStyle(
                  fontWeight: p.id == currentPlayer
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CarromPainter extends CustomPainter {
  final List<_Coin> coins;
  final Offset? dragStart;
  final Offset? dragCurrent;
  final ColorScheme scheme;

  _CarromPainter({
    required this.coins,
    required this.dragStart,
    required this.dragCurrent,
    required this.scheme,
  });

  static const double _boardSize = _CarromScreenState._boardSize;
  static const double _pocketRadius = _CarromScreenState._pocketRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / _boardSize;
    canvas.save();
    canvas.scale(scale, scale);

    // Board.
    final boardRect = const Rect.fromLTWH(0, 0, _boardSize, _boardSize);
    final boardPaint = Paint()..color = const Color(0xFFDCB77B);
    canvas.drawRRect(
      RRect.fromRectAndRadius(boardRect, const Radius.circular(18)),
      boardPaint,
    );

    final borderPaint = Paint()
      ..color = const Color(0xFF3B2412)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        boardRect.deflate(5),
        const Radius.circular(14),
      ),
      borderPaint,
    );

    // Playfield guide lines (cosmetic, matches a real board's centre square).
    final linePaint = Paint()
      ..color = const Color(0x552B1A0A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const c = _boardSize / 2;
    canvas.drawCircle(const Offset(c, c), 170, linePaint);
    canvas.drawCircle(const Offset(c, c), 30, linePaint);

    // Pockets.
    final pocketPaint = Paint()..color = Colors.black;
    for (final p in _CarromScreenState._pockets) {
      canvas.drawCircle(p, _pocketRadius, pocketPaint);
    }

    // Aim line.
    if (dragStart != null && dragCurrent != null) {
      final striker = coins.firstWhere((c) => c.kind == _CoinKind.striker);
      final pull = dragStart! - dragCurrent!;
      final distance = math.min(
        pull.distance,
        _CarromScreenState._maxPullDistance,
      );
      if (distance > 4) {
        final direction = pull / pull.distance;
        final aimPaint = Paint()
          ..color = scheme.primary.withValues(alpha: 0.85)
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round;
        final end = striker.pos + direction * (distance * 2.2);
        _drawDashedLine(canvas, striker.pos, end, aimPaint);

        final power = distance / _CarromScreenState._maxPullDistance;
        final meterPaint = Paint()
          ..color = Color.lerp(Colors.greenAccent, Colors.redAccent, power)!;
        canvas.drawCircle(striker.pos, 8 + power * 10, meterPaint);
      }
    }

    // Coins, back to front so the striker (drawn last) sits on top.
    final ordered = [
      ...coins.where((c) => c.kind != _CoinKind.striker),
      ...coins.where((c) => c.kind == _CoinKind.striker),
    ];
    for (final coin in ordered) {
      if (coin.potted) continue;
      _drawCoin(canvas, coin);
    }

    canvas.restore();
  }

  void _drawCoin(Canvas canvas, _Coin coin) {
    final fill = switch (coin.kind) {
      _CoinKind.white => const Color(0xFFF3EADB),
      _CoinKind.black => const Color(0xFF1B1B1B),
      _CoinKind.queen => const Color(0xFFE0344C),
      _CoinKind.striker => const Color(0xFF6FE3D6),
    };
    final shadow = Paint()..color = Colors.black.withValues(alpha: 0.25);
    canvas.drawCircle(
      coin.pos.translate(1.5, 2.5),
      coin.radius,
      shadow,
    );
    final paint = Paint()..color = fill;
    canvas.drawCircle(coin.pos, coin.radius, paint);
    final ring = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(coin.pos, coin.radius, ring);
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    const dashLength = 10.0;
    const gapLength = 8.0;
    final total = (b - a).distance;
    if (total == 0) return;
    final direction = (b - a) / total;
    var travelled = 0.0;
    while (travelled < total) {
      final segStart = a + direction * travelled;
      final segEndDist = math.min(travelled + dashLength, total);
      final segEnd = a + direction * segEndDist;
      canvas.drawLine(segStart, segEnd, paint);
      travelled += dashLength + gapLength;
    }
  }

  @override
  bool shouldRepaint(covariant _CarromPainter oldDelegate) => true;
}
