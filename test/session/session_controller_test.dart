import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:no_signal/session/session_controller.dart';

void main() {
  setUp(() {
    // Swaps the platform channel for an in-memory map, so these run on the PC
    // with no device attached.
    SharedPreferences.setMockInitialValues({});
  });

  group('roster', () {
    test('adds players and rejects blanks and exact duplicates', () {
      final s = SessionController();

      expect(s.addPlayer('Ragav'), isTrue);
      expect(s.addPlayer('  Priya  '), isTrue, reason: 'should trim');
      expect(s.addPlayer(''), isFalse);
      expect(s.addPlayer('   '), isFalse);
      expect(s.addPlayer('ragav'), isFalse, reason: 'case-insensitive dupe');

      expect(s.playerCount, 2);
      expect(s.players.map((p) => p.name), ['Ragav', 'Priya']);
    });

    test('players added in quick succession get distinct ids', () {
      // Regression: ids were built from the current microsecond alone, so a
      // burst of adds produced duplicates and two players shared one score.
      final s = SessionController();
      for (var i = 0; i < 20; i++) {
        s.addPlayer('Player $i');
      }
      final ids = s.players.map((p) => p.id).toSet();
      expect(ids.length, 20, reason: 'every player needs a unique id');
    });

    test('players list cannot be mutated from outside', () {
      final s = SessionController()..addPlayer('Ragav');
      expect(() => s.players.add(s.players.first), throwsUnsupportedError);
    });

    test('removing a player also drops their score', () {
      final s = SessionController()..addPlayer('Ragav');
      final id = s.players.first.id;
      s.applyRoundScores({id: 5});
      expect(s.scoreOf(id), 5);

      s.removePlayer(id);
      expect(s.playerCount, 0);
      expect(s.scoreOf(id), 0);
    });

    test('reorder moves a player to the exact destination index', () {
      final s = SessionController()
        ..addPlayer('A')
        ..addPlayer('B')
        ..addPlayer('C');

      // Drag the first player to the last slot. newIndex is the final
      // destination — no off-by-one adjustment inside the controller.
      s.reorder(0, 2);
      expect(s.players.map((p) => p.name), ['B', 'C', 'A']);

      s.reorder(2, 0);
      expect(s.players.map((p) => p.name), ['A', 'B', 'C']);
    });
  });

  group('scoring', () {
    test('round scores accumulate across rounds', () {
      final s = SessionController()
        ..addPlayer('A')
        ..addPlayer('B');
      final a = s.players[0].id;
      final b = s.players[1].id;

      s.applyRoundScores({a: 2});
      s.applyRoundScores({a: 3, b: 1});

      expect(s.scoreOf(a), 5);
      expect(s.scoreOf(b), 1);
    });

    test('ranked sorts by score descending, ties keep roster order', () {
      final s = SessionController()
        ..addPlayer('A')
        ..addPlayer('B')
        ..addPlayer('C');
      final ids = s.players.map((p) => p.id).toList();

      s.applyRoundScores({ids[1]: 10, ids[0]: 1, ids[2]: 1});

      expect(s.ranked.map((p) => p.name), ['B', 'A', 'C']);
    });

    test('resetScores clears points but keeps the roster', () {
      final s = SessionController()..addPlayer('A');
      s.applyRoundScores({s.players.first.id: 7});

      s.resetScores();

      expect(s.playerCount, 1);
      expect(s.scoreOf(s.players.first.id), 0);
    });
  });

  test('roster and scores survive a restart', () async {
    final first = SessionController()
      ..addPlayer('Ragav')
      ..addPlayer('Priya');
    first.applyRoundScores({first.players.first.id: 4});

    // Writes are fire-and-forget so the UI never blocks on disk; wait for the
    // last one before pretending the app was killed.
    await first.flushWrites();

    // A brand-new controller, as if the app had been killed and relaunched.
    final second = SessionController();
    await second.init();

    expect(second.players.map((p) => p.name), ['Ragav', 'Priya']);
    expect(second.scoreOf(second.players.first.id), 4);
  });
}
