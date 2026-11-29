import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/games/carrom/carrom_physics.dart';

Coin _coin(double x, double y, [CoinKind kind = CoinKind.white]) =>
    Coin(pos: Offset(x, y), radius: CarromPhysics.coinRadius, kind: kind);

void _run(List<Coin> coins) {
  for (var i = 0; i < 360 * 20 && CarromPhysics.anyMoving(coins); i++) {
    CarromPhysics.step(coins, 1 / 360);
  }
}

void main() {
  test('a sliding coin comes to a complete stop', () {
    final coin = _coin(500, 500)..vel = const Offset(900, 130);
    _run([coin]);
    expect(CarromPhysics.anyMoving([coin]), isFalse);
  });

  test('a coin shot into a corner is potted', () {
    final coin = _coin(200, 200)..vel = const Offset(-700, -700);
    _run([coin]);
    expect(coin.potted, isTrue);
  });

  test('the heavier striker carries on after hitting a coin', () {
    final striker = _coin(300, 500, CoinKind.striker)
      ..vel = const Offset(800, 0);
    final target = _coin(334, 500);
    CarromPhysics.step([striker, target], 1 / 360);
    expect(striker.vel.dx, greaterThan(0));
    expect(target.vel.dx, greaterThan(striker.vel.dx));
  });

  test('the striker is never placed on top of a coin', () {
    final blocker = _coin(500, CarromPhysics.baselineY);
    final spot = CarromPhysics.strikerSpot([blocker], 500);
    expect(
      (spot - blocker.pos).distance,
      greaterThanOrEqualTo(
        CarromPhysics.coinRadius + CarromPhysics.strikerRadius,
      ),
    );
  });
}
