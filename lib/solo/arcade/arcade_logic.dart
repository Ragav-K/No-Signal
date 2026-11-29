// PURE DART. The rules of the eight solo arcade games.
//
// Each game advances by `update(seconds)` and takes input through its own
// methods, so every one of them can be tested without a screen.
import 'dart:math';

abstract class ArcadeGame {
  final Random random;
  int score = 0;
  bool over = false;
  ArcadeGame([Random? random]) : random = random ?? Random();

  void update(double dt);
}

// --- Snake ---------------------------------------------------------------

typedef Point2 = ({int x, int y});

class SnakeGame extends ArcadeGame {
  static const side = 15;

  /// Head first.
  final List<Point2> body = [(x: 7, y: 7), (x: 6, y: 7), (x: 5, y: 7)];
  Point2 _heading = (x: 1, y: 0);
  final List<Point2> _turns = [];
  late Point2 food = _placeFood();
  double _wait = 0;

  SnakeGame([super.random]);

  double get _interval => max(0.08, 0.2 - score * 0.004);

  /// Queues up to two turns, so a quick corner is not lost between steps.
  void turn(int x, int y) {
    final last = _turns.isEmpty ? _heading : _turns.last;
    final reverses = x == -last.x && y == -last.y;
    final same = x == last.x && y == last.y;
    if (!reverses && !same && _turns.length < 2) _turns.add((x: x, y: y));
  }

  Point2 _placeFood() {
    final free = [
      for (var y = 0; y < side; y++)
        for (var x = 0; x < side; x++)
          if (!body.contains((x: x, y: y))) (x: x, y: y),
    ];
    if (free.isEmpty) {
      over = true;
      return body.first;
    }
    return free[random.nextInt(free.length)];
  }

  void step() {
    if (over) return;
    if (_turns.isNotEmpty) _heading = _turns.removeAt(0);
    final head = (x: body.first.x + _heading.x, y: body.first.y + _heading.y);
    final eats = head == food;
    // The tail moves out of the way unless the snake is growing.
    final solid = eats ? body : body.sublist(0, body.length - 1);
    if (head.x < 0 ||
        head.y < 0 ||
        head.x >= side ||
        head.y >= side ||
        solid.contains(head)) {
      over = true;
      return;
    }
    body.insert(0, head);
    if (eats) {
      score++;
      food = _placeFood();
    } else {
      body.removeLast();
    }
  }

  @override
  void update(double dt) {
    _wait += dt;
    while (!over && _wait >= _interval) {
      _wait -= _interval;
      step();
    }
  }
}

// --- Tetris --------------------------------------------------------------

class TetrisGame extends ArcadeGame {
  static const width = 10, height = 18;

  static const _shapes = [
    [(0, 1), (1, 1), (2, 1), (3, 1)], // I
    [(1, 0), (2, 0), (1, 1), (2, 1)], // O
    [(1, 0), (0, 1), (1, 1), (2, 1)], // T
    [(1, 0), (2, 0), (0, 1), (1, 1)], // S
    [(0, 0), (1, 0), (1, 1), (2, 1)], // Z
    [(0, 0), (0, 1), (1, 1), (2, 1)], // J
    [(2, 0), (0, 1), (1, 1), (2, 1)], // L
  ];

  /// 0 is empty, otherwise the piece number from 1.
  final List<int> cells = List.filled(width * height, 0);
  final List<int> _bag = [];
  List<(int, int)> blocks = const [];
  int kind = 0, x = 0, y = 0, lines = 0;
  double _wait = 0;

  TetrisGame([super.random]) {
    spawn();
  }

  /// Seven-bag: every piece turns up once before any repeats.
  void spawn() {
    if (_bag.isEmpty) {
      _bag.addAll(List.generate(7, (i) => i)..shuffle(random));
    }
    kind = _bag.removeLast();
    blocks = _shapes[kind];
    x = 3;
    y = 0;
    if (!_fits(blocks, x, y)) over = true;
  }

  bool _fits(List<(int, int)> shape, int atX, int atY) => shape.every((b) {
    final cx = atX + b.$1, cy = atY + b.$2;
    return cx >= 0 &&
        cx < width &&
        cy >= 0 &&
        cy < height &&
        cells[cy * width + cx] == 0;
  });

  bool _shift(int dx, int dy) {
    if (over || !_fits(blocks, x + dx, y + dy)) return false;
    x += dx;
    y += dy;
    return true;
  }

  void left() => _shift(-1, 0);
  void right() => _shift(1, 0);

  void rotate() {
    if (over || kind == 1) return;
    final size = kind == 0 ? 3 : 2;
    final turned = [for (final b in blocks) (size - b.$2, b.$1)];
    // Nudge away from a wall if the turn would not otherwise fit.
    for (final kick in const [0, -1, 1, -2, 2]) {
      if (_fits(turned, x + kick, y)) {
        blocks = turned;
        x += kick;
        return;
      }
    }
  }

  void softDrop() {
    if (over) return;
    if (!_shift(0, 1)) _lock();
  }

  void hardDrop() {
    if (over) return;
    while (_shift(0, 1)) {
      score++;
    }
    _lock();
  }

  void _lock() {
    for (final b in blocks) {
      cells[(y + b.$2) * width + x + b.$1] = kind + 1;
    }
    clearLines();
    spawn();
  }

  void clearLines() {
    final kept = [
      for (var row = 0; row < height; row++)
        if (cells.sublist(row * width, (row + 1) * width).contains(0))
          ...cells.sublist(row * width, (row + 1) * width),
    ];
    final cleared = height - kept.length ~/ width;
    if (cleared == 0) return;
    cells.setAll(0, [...List.filled(cleared * width, 0), ...kept]);
    lines += cleared;
    score += const [0, 100, 300, 500, 800][cleared];
  }

  @override
  void update(double dt) {
    _wait += dt;
    final interval = max(0.1, 0.7 - (lines ~/ 5) * 0.07);
    while (!over && _wait >= interval) {
      _wait -= interval;
      softDrop();
    }
  }
}

// --- The action games, all in a 1 x 1 field ------------------------------

/// Tap to flap through the gaps.
class TapperGame extends ArcadeGame {
  static const birdX = 0.28, radius = 0.028;
  static const gateWidth = 0.14, gap = 0.28;

  double y = 0.5, velocity = 0;
  final List<({double x, double gapY, bool passed})> gates = [];

  TapperGame([super.random]);

  void flap() {
    if (!over) velocity = -0.62;
  }

  @override
  void update(double dt) {
    if (over) return;
    velocity += 1.9 * dt;
    y += velocity * dt;
    if (gates.isEmpty || gates.last.x < 0.55) {
      gates.add((
        x: 1.1,
        gapY: 0.25 + random.nextDouble() * 0.5,
        passed: false,
      ));
    }
    for (var i = 0; i < gates.length; i++) {
      var g = gates[i];
      g = (x: g.x - 0.32 * dt, gapY: g.gapY, passed: g.passed);
      if (!g.passed && g.x + gateWidth < birdX - radius) {
        score++;
        g = (x: g.x, gapY: g.gapY, passed: true);
      }
      gates[i] = g;
      final level = birdX + radius > g.x && birdX - radius < g.x + gateWidth;
      if (level && (y - g.gapY).abs() > gap / 2 - radius) over = true;
    }
    gates.removeWhere((g) => g.x < -gateWidth);
    if (y > 1 - radius || y < radius) over = true;
  }
}

/// Jump the cacti.
class DinoGame extends ArcadeGame {
  static const dinoX = 0.14, dinoWidth = 0.07;

  /// Height of the dinosaur's feet above the ground.
  double height = 0, velocity = 0, distance = 0;
  double _nextGap = 0.3;
  final List<({double x, double width, double height})> cacti = [];

  DinoGame([super.random]);

  void jump() {
    if (!over && height == 0) velocity = 1.25;
  }

  @override
  void update(double dt) {
    if (over) return;
    final speed = min(0.95, 0.45 + distance * 0.015);
    distance += speed * dt;
    score = (distance * 10).floor();

    if (height > 0 || velocity > 0) {
      velocity -= 3.8 * dt;
      height += velocity * dt;
      if (height <= 0) {
        height = 0;
        velocity = 0;
      }
    }

    if (cacti.isEmpty || cacti.last.x < 1 - _nextGap) {
      cacti.add((
        x: 1.05,
        width: 0.03 + random.nextDouble() * 0.04,
        height: 0.06 + random.nextDouble() * 0.06,
      ));
      // Always leaves room to land before the next one.
      _nextGap = speed * 0.8 + random.nextDouble() * 0.35;
    }
    for (var i = 0; i < cacti.length; i++) {
      final c = cacti[i];
      final x = c.x - speed * dt;
      cacti[i] = (x: x, width: c.width, height: c.height);
      // The hit box is slightly forgiving at both ends.
      if (x < dinoX + dinoWidth - 0.015 &&
          x + c.width > dinoX + 0.015 &&
          height < c.height - 0.01) {
        over = true;
      }
    }
    cacti.removeWhere((c) => c.x < -c.width);
  }
}

/// A ball in the unit square.
class Ball {
  double x, y, vx, vy;
  Ball(this.x, this.y, this.vx, this.vy);
  static const radius = 0.018;

  void move(double dt) {
    x += vx * dt;
    y += vy * dt;
    if (x < radius && vx < 0 || x > 1 - radius && vx > 0) vx = -vx;
  }

  /// Bounces off a paddle whose face is at [faceY]. Where it lands on the
  /// paddle decides the angle, which is how you aim.
  bool bounceOff(double paddleX, double faceY, double halfWidth) {
    final falling = faceY > 0.5;
    if (falling ? vy <= 0 : vy >= 0) return false;
    final reached = falling
        ? y + radius >= faceY && y < faceY + 0.03
        : y - radius <= faceY && y > faceY - 0.03;
    final offset = (x - paddleX) / (halfWidth + radius);
    if (!reached || offset.abs() > 1) return false;
    final speed = min(1.25, sqrt(vx * vx + vy * vy) * 1.03);
    final angle = offset * 1.05;
    vx = speed * sin(angle);
    vy = speed * cos(angle) * (falling ? -1 : 1);
    return true;
  }
}

class BreakoutGame extends ArcadeGame {
  static const columns = 7, rows = 5;
  static const paddleY = 0.92, paddleHalf = 0.1;
  static const brickTop = 0.1, brickHeight = 0.05;

  double paddleX = 0.5;
  int lives = 3, level = 1;
  bool served = false;
  final Set<int> bricks = {for (var i = 0; i < columns * rows; i++) i};
  Ball ball = Ball(0.5, paddleY - 0.03, 0, 0);

  BreakoutGame([super.random]);

  void movePaddle(double x) {
    paddleX = x.clamp(paddleHalf, 1 - paddleHalf);
    if (!served) ball.x = paddleX;
  }

  void serve() {
    if (served || over) return;
    served = true;
    final speed = 0.62 + level * 0.06;
    final angle = (random.nextDouble() - 0.5) * 0.9;
    ball.vx = speed * sin(angle);
    ball.vy = -speed * cos(angle);
  }

  void _park() {
    served = false;
    ball = Ball(paddleX, paddleY - 0.03, 0, 0);
  }

  @override
  void update(double dt) {
    if (over || !served) return;
    // Small slices, so a fast ball cannot pass through a brick.
    for (var left = dt; left > 0 && served; left -= 0.008) {
      _advance(min(left, 0.008));
    }
  }

  void _advance(double dt) {
    ball.move(dt);
    if (ball.y < Ball.radius && ball.vy < 0) ball.vy = -ball.vy;
    ball.bounceOff(paddleX, paddleY, paddleHalf);

    final row = ((ball.y - brickTop) / brickHeight).floor();
    final column = (ball.x * columns).floor().clamp(0, columns - 1);
    final index = row * columns + column;
    if (row >= 0 && row < rows && bricks.remove(index)) {
      score += 10;
      // Coming in from the side flips sideways, otherwise up and down.
      final before = ball.x - ball.vx * dt;
      if ((before * columns).floor() != column) {
        ball.vx = -ball.vx;
      } else {
        ball.vy = -ball.vy;
      }
      if (bricks.isEmpty) {
        level++;
        bricks.addAll([for (var i = 0; i < columns * rows; i++) i]);
        _park();
        return;
      }
    }

    if (ball.y > 1) {
      lives--;
      if (lives == 0) {
        over = true;
        // Ends the slice loop as well as the game.
        served = false;
      } else {
        _park();
      }
    }
  }
}

class PongGame extends ArcadeGame {
  static const paddleHalf = 0.11, yourY = 0.94, aiY = 0.06;
  static const target = 7;

  /// The AI is deliberately slower than a hard shot, so it can be beaten.
  static const aiSpeed = 0.46;

  double paddleX = 0.5, aiX = 0.5;
  int aiScore = 0;
  late Ball ball;
  double _pause = 0.8;
  double _aim = 0;

  PongGame([super.random]) {
    _serve(towardsYou: true);
  }

  void movePaddle(double x) => paddleX = x.clamp(paddleHalf, 1 - paddleHalf);

  void _serve({required bool towardsYou}) {
    final angle = (random.nextDouble() - 0.5) * 1.0;
    ball = Ball(
      0.5,
      0.5,
      0.65 * sin(angle),
      0.65 * cos(angle) * (towardsYou ? 1 : -1),
    );
    _pause = 0.8;
  }

  @override
  void update(double dt) {
    if (over) return;
    if (_pause > 0) {
      _pause -= dt;
      return;
    }
    for (var left = dt; left > 0 && !over; left -= 0.008) {
      _advance(min(left, 0.008));
    }
  }

  void _advance(double dt) {
    ball.move(dt);
    final goal = ball.vy < 0 ? ball.x + _aim : 0.5;
    final reach = aiSpeed * dt;
    aiX = (aiX + (goal - aiX).clamp(-reach, reach)).clamp(
      paddleHalf,
      1 - paddleHalf,
    );

    if (ball.bounceOff(paddleX, yourY, paddleHalf)) {
      // A fresh misjudgement for every return.
      _aim = (random.nextDouble() - 0.5) * 0.16;
    }
    ball.bounceOff(aiX, aiY, paddleHalf);

    if (ball.y < 0) {
      score++;
      if (score >= target) {
        over = true;
      } else {
        _serve(towardsYou: false);
      }
    } else if (ball.y > 1) {
      aiScore++;
      if (aiScore >= target) {
        over = true;
      } else {
        _serve(towardsYou: true);
      }
    }
  }
}

// --- Whack ---------------------------------------------------------------

class WhackGame extends ArcadeGame {
  static const holes = 9;
  double remaining = 30;

  /// Hole number to seconds left before the mole ducks.
  final Map<int, double> moles = {};
  final Set<int> bombs = {};
  double _next = 0.4;

  WhackGame([super.random]);

  void hit(int hole) {
    if (over || !moles.containsKey(hole)) return;
    moles.remove(hole);
    score = bombs.remove(hole) ? max(0, score - 3) : score + 1;
  }

  @override
  void update(double dt) {
    if (over) return;
    remaining -= dt;
    if (remaining <= 0) {
      remaining = 0;
      over = true;
      moles.clear();
      bombs.clear();
      return;
    }
    moles.updateAll((_, left) => left - dt);
    moles.removeWhere((_, left) => left <= 0);
    bombs.removeWhere((hole) => !moles.containsKey(hole));

    _next -= dt;
    if (_next > 0) return;
    // Moles get quicker as time runs out.
    final pace = 0.4 + 0.6 * remaining / 30;
    _next = 0.65 * pace;
    final free = [
      for (var i = 0; i < holes; i++)
        if (!moles.containsKey(i)) i,
    ];
    if (free.isEmpty) return;
    final hole = free[random.nextInt(free.length)];
    moles[hole] = 0.5 + 0.8 * pace;
    if (random.nextDouble() < 0.18) bombs.add(hole);
  }
}

// --- Simon ---------------------------------------------------------------

class SimonGame extends ArcadeGame {
  final List<int> sequence = [];

  /// The pad currently glowing, if any.
  int? lit;
  bool listening = false;
  int _entered = 0;
  double _clock = 0;
  double _flash = 0;

  SimonGame([super.random]) {
    _extend();
  }

  void _extend() {
    sequence.add(random.nextInt(4));
    listening = false;
    _entered = 0;
    _clock = -0.7;
  }

  double get _beat => max(0.35, 0.65 - sequence.length * 0.02);

  void press(int pad) {
    if (over || !listening) return;
    lit = pad;
    _flash = 0.22;
    if (pad != sequence[_entered]) {
      over = true;
      return;
    }
    _entered++;
    if (_entered == sequence.length) {
      score = sequence.length;
      _extend();
    }
  }

  @override
  void update(double dt) {
    if (_flash > 0) {
      _flash -= dt;
      if (_flash <= 0) lit = null;
    }
    if (over || listening) return;
    _clock += dt;
    if (_clock < 0) return;
    final index = _clock ~/ _beat;
    if (index >= sequence.length) {
      lit = null;
      listening = true;
    } else {
      // A gap between flashes, so a repeated pad can be told apart.
      lit = _clock - index * _beat < _beat * 0.65 ? sequence[index] : null;
    }
  }
}
