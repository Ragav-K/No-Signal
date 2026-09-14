import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/bomb_pass/bomb_pass_screen.dart';
import 'package:no_signal/games/bomb_pass/bomb_pass_state.dart';
import 'package:no_signal/games/bomb_pass/bomb_pass_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/session/session_controller.dart';
import 'package:no_signal/shell/game_module.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// The bomb ticks in your hand, and the tick must not give the fuse away.
///
/// This is a privacy test wearing a haptics costume. [BombPassState.fuseMillis]
/// is the most spoiler-ish value in the app — the engine keeps it out of every
/// view except the timekeeper's — and it would be undone entirely by a tick
/// that quickened towards the end, because anybody counting under their breath
/// would hear the round coming.
void main() {
  const engine = BombPassEngine();

  late List<String> haptics;

  List<Player> players(int n) => [
    for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
  ];

  setUp(() {
    haptics = [];
    // Catch the platform calls `HapticFeedback` makes, so the test can count
    // ticks without a phone in the room.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            haptics.add('${call.arguments}');
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pumpRound(WidgetTester tester, int seed) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [ChangeNotifierProvider.value(value: SessionController())],
        child: MaterialApp(
          home: BombPassScreen(
            args: GameLaunchArgs(players: players(4), seed: seed),
          ),
        ),
      ),
    );
  }

  /// The fuse this seed produces, read the only legitimate way.
  int fuseFor(int seed) => engine
      .viewFor(
        engine.createInitialState(GameSetup(players: players(4), seed: seed)),
        'p0',
      )
      .fuseMillis!;

  testWidgets('the bomb ticks while the fuse burns', (tester) async {
    await pumpRound(tester, 1);
    expect(haptics, isEmpty, reason: 'nothing before the first tick');

    await tester.pump(BombPassScreen.tickInterval);
    expect(haptics, hasLength(1));

    await tester.pump(BombPassScreen.tickInterval);
    expect(haptics, hasLength(2));

    // Leave the round before the fuse runs out, so the widget's timers are
    // cancelled and the test does not end with one pending.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the tick is evenly spaced, and never speeds up', (tester) async {
    await pumpRound(tester, 1);
    final fuse = fuseFor(1);

    // Walk the whole fuse one tick at a time and check the count is exactly
    // what a constant interval predicts. A tick that quickened anywhere would
    // overshoot.
    final ticks = fuse ~/ BombPassScreen.tickInterval.inMilliseconds;
    for (var i = 1; i <= ticks; i++) {
      await tester.pump(BombPassScreen.tickInterval);
      expect(
        haptics.where((h) => h.contains('selectionClick')).length,
        i,
        reason: 'tick $i of $ticks came at the wrong time',
      );
    }

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a long fuse and a short one tick identically', (tester) async {
    // The heart of it. Two seeds with genuinely different fuses; for as long
    // as both are still burning, the two rounds must be indistinguishable to
    // anybody holding the phone.
    var shortSeed = -1;
    var longSeed = -1;
    for (var seed = 0; seed < 400; seed++) {
      final fuse = fuseFor(seed);
      if (fuse < 25000 && shortSeed < 0) shortSeed = seed;
      if (fuse > 55000 && longSeed < 0) longSeed = seed;
      if (shortSeed >= 0 && longSeed >= 0) break;
    }
    expect(shortSeed, isNot(-1), reason: 'no short fuse found');
    expect(longSeed, isNot(-1), reason: 'no long fuse found');
    expect(fuseFor(longSeed) - fuseFor(shortSeed), greaterThan(25000));

    // Ten ticks into the short round.
    await pumpRound(tester, shortSeed);
    for (var i = 0; i < 10; i++) {
      await tester.pump(BombPassScreen.tickInterval);
    }
    final shortRound = [...haptics];
    await tester.pumpWidget(const SizedBox.shrink());

    // Ten ticks into the long round.
    haptics = [];
    await pumpRound(tester, longSeed);
    for (var i = 0; i < 10; i++) {
      await tester.pump(BombPassScreen.tickInterval);
    }
    final longRound = [...haptics];
    await tester.pumpWidget(const SizedBox.shrink());

    // Identical, right down to the kind of buzz. Thirty seconds of difference
    // in the fuse and not one thing the hand could tell apart.
    expect(shortRound, longRound);
    expect(shortRound, hasLength(10));
  });

  testWidgets('going off is unmistakable, and different from a tick', (
    tester,
  ) async {
    await pumpRound(tester, 1);
    final fuse = fuseFor(1);

    await tester.pump(Duration(milliseconds: fuse + 250));

    final bangs = haptics.where((h) => h.contains('heavyImpact')).length;
    // Three knocks, so whoever is holding it knows before they have looked.
    expect(bangs, 3);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
