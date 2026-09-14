import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/round_prompts.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/bomb_pass/bomb_pass_engine.dart';
import 'package:no_signal/games/bomb_pass/bomb_pass_state.dart';

const engine = BombPassEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

BombPassState _apply(BombPassState s, BombPassMove m) {
  final outcome = engine.applyMove(s, m);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

void main() {
  group('dealing', () {
    test('needs three players', () {
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 3)),
        returnsNormally,
      );
    });

    test('deals a category from the bank', () {
      for (var seed = 0; seed < 30; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(kBombCategories, contains(s.category));
      }
    });

    test('the fuse always lands inside its bounds', () {
      for (var seed = 0; seed < 200; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(
          s.fuseMillis,
          greaterThanOrEqualTo(BombPassState.kMinFuseMillis),
        );
        expect(s.fuseMillis, lessThan(BombPassState.kMaxFuseMillis));
      }
    });

    test('the fuse length actually varies', () {
      final fuses = {
        for (var seed = 0; seed < 40; seed++)
          engine.createInitialState(_setup(seed: seed)).fuseMillis,
      };
      // A predictable fuse is no fuse at all.
      expect(fuses.length, greaterThan(20));
    });

    test('the same seed deals the same fuse', () {
      final a = engine.createInitialState(_setup(seed: 5));
      final b = engine.createInitialState(_setup(seed: 5));

      expect(a.fuseMillis, b.fuseMillis);
      expect(a.category, b.category);
    });
  });

  group('the hidden fuse (architecture rule #3)', () {
    test('only the timekeeper is handed the fuse length', () {
      final s = engine.createInitialState(_setup(players: 4));

      final keeper = engine.viewFor(s, s.timekeeperId);
      expect(keeper.youAreTimekeeper, isTrue);
      expect(keeper.fuseMillis, s.fuseMillis);

      for (final id in s.playerOrder.where((id) => id != s.timekeeperId)) {
        final view = engine.viewFor(s, id);
        expect(view.youAreTimekeeper, isFalse);
        expect(
          view.fuseMillis,
          isNull,
          reason: 'a player who can read the fuse just waits out the clock',
        );
      }
    });

    test('the category is public — only the fuse is secret', () {
      final s = engine.createInitialState(_setup(players: 4));
      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).category, s.category);
      }
    });

    test('the fuse becomes trivia once the round is over', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = _apply(s, Detonate(s.timekeeperId));
      s = _apply(s, const BlameHolder('p1'));

      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).revealedFuseMillis, s.fuseMillis);
      }
    });
  });

  group('detonating', () {
    test('only the timekeeper may detonate', () {
      final s = engine.createInitialState(_setup(players: 4));
      final notKeeper = s.playerOrder.firstWhere((id) => id != s.timekeeperId);

      // Without this guard, any client in Step 9 could blow the bomb on demand.
      expect(
        engine.applyMove(s, Detonate(notKeeper)),
        isA<MoveRejected<BombPassState>>(),
      );
      expect(s.phase, BombPassPhase.ticking);

      expect(_apply(s, Detonate(s.timekeeperId)).phase, BombPassPhase.blaming);
    });

    test('cannot detonate twice', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, Detonate(s.timekeeperId));

      expect(
        engine.applyMove(s, Detonate(s.timekeeperId)),
        isA<MoveRejected<BombPassState>>(),
      );
    });

    test('cannot blame anyone before it goes off', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const BlameHolder('p1')),
        isA<MoveRejected<BombPassState>>(),
      );
    });

    test('an unknown holder is rejected', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, Detonate(s.timekeeperId));

      expect(
        engine.applyMove(s, const BlameHolder('ghost')),
        isA<MoveRejected<BombPassState>>(),
      );
    });
  });

  group('scoring', () {
    test('no score until someone is blamed', () {
      var s = engine.createInitialState(_setup());
      expect(engine.roundScores(s), isEmpty);

      s = _apply(s, Detonate(s.timekeeperId));
      expect(engine.roundScores(s), isEmpty);
    });

    test('everyone except the holder scores', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _apply(s, Detonate(s.timekeeperId));
      s = _apply(s, const BlameHolder('p2'));

      expect(engine.roundScores(s), {
        'p0': BombPassEngine.kSurvivorPoints,
        'p1': BombPassEngine.kSurvivorPoints,
        'p3': BombPassEngine.kSurvivorPoints,
      });
      expect(engine.roundScores(s).containsKey('p2'), isFalse);
    });

    test('the timekeeper can lose too', () {
      var s = engine.createInitialState(_setup(players: 3));
      s = _apply(s, Detonate(s.timekeeperId));
      s = _apply(s, BlameHolder(s.timekeeperId));

      // Holding the clock is not a shield — they pass the phone like everyone.
      expect(engine.roundScores(s).containsKey(s.timekeeperId), isFalse);
    });
  });

  group('purity and serialisation', () {
    test('applyMove does not mutate what it was given', () {
      final s = engine.createInitialState(_setup());
      engine.applyMove(s, Detonate(s.timekeeperId));
      expect(s.phase, BombPassPhase.ticking);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <BombPassMove>[
        const Detonate('p0'),
        const BlameHolder('p2'),
      ]) {
        expect(
          engine.moveToJson(engine.moveFromJson(engine.moveToJson(m))),
          engine.moveToJson(m),
        );
      }
      expect(
        () => engine.moveFromJson({'type': 'nonsense'}),
        throwsArgumentError,
      );
    });

    test('a non-timekeeper view round-trips with the fuse still hidden', () {
      final s = engine.createInitialState(_setup(players: 4));
      final id = s.playerOrder.firstWhere((i) => i != s.timekeeperId);

      final back = engine.viewFromJson(
        engine.viewToJson(engine.viewFor(s, id)),
      );

      expect(back.fuseMillis, isNull);
      expect(back.youAreTimekeeper, isFalse);
      expect(back.category, s.category);
    });
  });
}
