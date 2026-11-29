// Carrom's table physics, kept apart from the widget so it can be tested.
import 'dart:ui' show Offset;

enum CoinKind { white, black, queen, striker }

class Coin {
  Offset pos;
  Offset vel = Offset.zero;
  final double radius;
  final double mass;
  final CoinKind kind;
  bool potted = false;

  Coin({required this.pos, required this.radius, required this.kind})
    // The striker is heavier than a coin, so it drives through a cluster
    // instead of stopping dead on the first thing it touches.
    : mass = kind == CoinKind.striker ? 2.8 : 1.0;
}

abstract final class CarromPhysics {
  static const double boardSize = 1000;
  static const double margin = 46;
  static const double pocketRadius = 34;
  static const double coinRadius = 17;
  static const double strikerRadius = 21;
  static const double baselineY = boardSize - margin - 60;
  static const double minStrikerX = 200;
  static const double maxStrikerX = boardSize - 200;

  /// Sliding friction: speed lost per second, whatever the speed.
  static const double deceleration = 420;

  /// A little speed-proportional drag so hard shots do not rattle forever.
  static const double drag = 0.35;

  static const double wallRestitution = 0.75;
  static const double coinRestitution = 0.93;

  static const List<Offset> pockets = [
    Offset(margin, margin),
    Offset(boardSize - margin, margin),
    Offset(margin, boardSize - margin),
    Offset(boardSize - margin, boardSize - margin),
  ];

  /// Advances the table by [dt] seconds and returns anything potted.
  /// [dt] should be small enough that no coin crosses half its radius.
  static List<Coin> step(List<Coin> coins, double dt) {
    final potted = <Coin>[];
    final live = coins.where((c) => !c.potted).toList();

    for (final c in live) {
      c.pos += c.vel * dt;
      final speed = c.vel.distance;
      if (speed == 0) continue;
      final next = speed - (deceleration + speed * drag) * dt;
      c.vel = next <= 0 ? Offset.zero : c.vel * (next / speed);
    }

    for (var i = 0; i < live.length; i++) {
      for (var j = i + 1; j < live.length; j++) {
        _collide(live[i], live[j]);
      }
    }

    // Pockets before walls, so a coin heading into a corner falls in.
    for (final c in live) {
      if (pockets.any((p) => (c.pos - p).distance < pocketRadius)) {
        c.potted = true;
        c.vel = Offset.zero;
        potted.add(c);
      } else {
        _bounce(c);
      }
    }
    return potted;
  }

  static void _bounce(Coin c) {
    final lo = margin + c.radius;
    final hi = boardSize - margin - c.radius;
    var x = c.pos.dx, y = c.pos.dy, vx = c.vel.dx, vy = c.vel.dy;
    // Only reverse a coin that is still heading into the wall.
    if ((x < lo && vx < 0) || (x > hi && vx > 0)) vx = -vx * wallRestitution;
    if ((y < lo && vy < 0) || (y > hi && vy > 0)) vy = -vy * wallRestitution;
    x = x.clamp(lo, hi);
    y = y.clamp(lo, hi);
    c.pos = Offset(x, y);
    c.vel = Offset(vx, vy);
  }

  static void _collide(Coin a, Coin b) {
    final delta = a.pos - b.pos;
    final dist = delta.distance;
    final minDist = a.radius + b.radius;
    if (dist == 0 || dist >= minDist) return;

    final normal = delta / dist;
    final inverseA = 1 / a.mass, inverseB = 1 / b.mass;
    final inverseSum = inverseA + inverseB;

    // Separate them, the lighter one giving way more.
    final push = (minDist - dist) / inverseSum;
    a.pos += normal * (push * inverseA);
    b.pos -= normal * (push * inverseB);

    final rel = a.vel - b.vel;
    final along = rel.dx * normal.dx + rel.dy * normal.dy;
    if (along >= 0) return; // already separating

    final impulse = -(1 + coinRestitution) * along / inverseSum;
    a.vel += normal * (impulse * inverseA);
    b.vel -= normal * (impulse * inverseB);
  }

  static bool anyMoving(List<Coin> coins) =>
      coins.any((c) => !c.potted && c.vel != Offset.zero);

  /// The free spot on the baseline closest to [wantedX], so the striker is
  /// never placed on top of a coin that came to rest there.
  static Offset strikerSpot(List<Coin> coins, double wantedX) {
    bool free(double x) => coins.every(
      (c) =>
          c.potted ||
          c.kind == CoinKind.striker ||
          (c.pos - Offset(x, baselineY)).distance >= c.radius + strikerRadius,
    );

    final start = wantedX.clamp(minStrikerX, maxStrikerX);
    for (var d = 0.0; d <= maxStrikerX - minStrikerX; d += 2) {
      for (final x in [start - d, start + d]) {
        if (x >= minStrikerX && x <= maxStrikerX && free(x)) {
          return Offset(x, baselineY);
        }
      }
    }
    return Offset(start, baselineY);
  }
}
