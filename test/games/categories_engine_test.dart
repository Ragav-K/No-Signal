import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/round_prompts.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/categories/categories_engine.dart';
import 'package:no_signal/games/categories/categories_state.dart';

const engine = CategoriesEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

CategoriesState _apply(CategoriesState s, CategoriesMove m) {
  final outcome = engine.applyMove(s, m);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

void main() {
  group('dealing', () {
    test('needs two players', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
    });

    test('deals exactly five distinct categories', () {
      final s = engine.createInitialState(_setup());

      expect(s.categories, hasLength(CategoriesState.kCategoryCount));
      expect(s.categories.toSet().length, s.categories.length);
      for (final c in s.categories) {
        expect(kScattergoriesCategories, contains(c));
      }
    });

    test('deals a playable letter', () {
      for (var seed = 0; seed < 60; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(kScattergoriesLetters, contains(s.letter));
      }
    });

    test('never deals the letters nobody can answer', () {
      // A round where the whole table blanks isn't hard, it's a wasted two
      // minutes — and the app gets blamed.
      final dealt = {
        for (var seed = 0; seed < 200; seed++)
          engine.createInitialState(_setup(seed: seed)).letter,
      };
      expect(dealt.intersection({'Q', 'X', 'Z', 'Y', 'U'}), isEmpty);
    });

    test('the letter varies between rounds', () {
      final letters = {
        for (var seed = 0; seed < 40; seed++)
          engine.createInitialState(_setup(seed: seed)).letter,
      };
      expect(letters.length, greaterThan(3));
    });

    test('the same seed deals the same round', () {
      final a = engine.createInitialState(_setup(seed: 9));
      final b = engine.createInitialState(_setup(seed: 9));

      expect(a.letter, b.letter);
      expect(a.categories, b.categories);
    });
  });

  group('phase flow', () {
    test('writing -> scoring -> result', () {
      var s = engine.createInitialState(_setup(players: 2));
      expect(s.phase, CategoriesPhase.writing);

      s = _apply(s, const StartScoring());
      expect(s.phase, CategoriesPhase.scoring);

      s = _apply(s, const RecordScore(playerId: 'p0', accepted: 3));
      s = _apply(s, const RecordScore(playerId: 'p1', accepted: 5));
      expect(s.everyoneScored, isTrue);

      s = _apply(s, const FinishRound());
      expect(s.phase, CategoriesPhase.result);
      expect(engine.isComplete(s), isTrue);
    });

    test('out-of-phase moves are rejected', () {
      final fresh = engine.createInitialState(_setup());

      expect(
        engine.applyMove(fresh, const RecordScore(playerId: 'p0', accepted: 1)),
        isA<MoveRejected<CategoriesState>>(),
      );
      expect(
        engine.applyMove(fresh, const FinishRound()),
        isA<MoveRejected<CategoriesState>>(),
      );

      final scoring = _apply(fresh, const StartScoring());
      expect(
        engine.applyMove(scoring, const StartScoring()),
        isA<MoveRejected<CategoriesState>>(),
      );
    });

    test('everyoneScored is false until every player is recorded', () {
      var s = _apply(
        engine.createInitialState(_setup(players: 3)),
        const StartScoring(),
      );
      expect(s.everyoneScored, isFalse);

      s = _apply(s, const RecordScore(playerId: 'p0', accepted: 2));
      s = _apply(s, const RecordScore(playerId: 'p1', accepted: 2));
      expect(s.everyoneScored, isFalse);

      s = _apply(s, const RecordScore(playerId: 'p2', accepted: 0));
      expect(s.everyoneScored, isTrue);
    });
  });

  group('recording scores', () {
    test('a score can be corrected before finishing', () {
      var s = _apply(
        engine.createInitialState(_setup(players: 2)),
        const StartScoring(),
      );

      s = _apply(s, const RecordScore(playerId: 'p0', accepted: 2));
      s = _apply(s, const RecordScore(playerId: 'p0', accepted: 4));

      expect(s.acceptedBy('p0'), 4);
    });

    test('impossible counts are rejected', () {
      final s = _apply(
        engine.createInitialState(_setup()),
        const StartScoring(),
      );

      expect(
        engine.applyMove(s, const RecordScore(playerId: 'p0', accepted: -1)),
        isA<MoveRejected<CategoriesState>>(),
      );
      expect(
        engine.applyMove(s, const RecordScore(playerId: 'p0', accepted: 6)),
        isA<MoveRejected<CategoriesState>>(),
      );
      // The bounds themselves are fine.
      expect(
        _apply(s, const RecordScore(playerId: 'p0', accepted: 0)),
        isNotNull,
      );
      expect(
        _apply(s, const RecordScore(playerId: 'p0', accepted: 5)),
        isNotNull,
      );
    });

    test('an unknown player is rejected', () {
      final s = _apply(
        engine.createInitialState(_setup()),
        const StartScoring(),
      );
      expect(
        engine.applyMove(s, const RecordScore(playerId: 'ghost', accepted: 1)),
        isA<MoveRejected<CategoriesState>>(),
      );
    });
  });

  group('scoring', () {
    CategoriesState scored(Map<String, int> counts, {int players = 3}) {
      var s = _apply(
        engine.createInitialState(_setup(players: players)),
        const StartScoring(),
      );
      counts.forEach((id, n) {
        s = _apply(s, RecordScore(playerId: id, accepted: n));
      });
      return _apply(s, const FinishRound());
    }

    test('no score before the round is over', () {
      final s = _apply(
        engine.createInitialState(_setup()),
        const StartScoring(),
      );
      expect(engine.roundScores(s), isEmpty);
    });

    test('a point per answer, plus a bonus for topping the round', () {
      final s = scored({'p0': 4, 'p1': 2, 'p2': 0});

      expect(engine.roundScores(s), {
        'p0': 4 * CategoriesEngine.kPerAnswer + CategoriesEngine.kRoundWinBonus,
        'p1': 2 * CategoriesEngine.kPerAnswer,
      });
    });

    test('a tie for top shares the bonus', () {
      final s = scored({'p0': 3, 'p1': 3, 'p2': 1});
      final scores = engine.roundScores(s);

      expect(scores['p0'], scores['p1']);
      expect(
        scores['p0'],
        3 * CategoriesEngine.kPerAnswer + CategoriesEngine.kRoundWinBonus,
      );
    });

    test('an all-zero round awards no bonus to anyone', () {
      // Everybody blanked. Nobody "won" it.
      final s = scored({'p0': 0, 'p1': 0, 'p2': 0});
      expect(engine.roundScores(s), isEmpty);
    });
  });

  group('views', () {
    test('everything is public — all views match', () {
      var s = _apply(
        engine.createInitialState(_setup(players: 3)),
        const StartScoring(),
      );
      s = _apply(s, const RecordScore(playerId: 'p0', accepted: 3));

      final views = s.playerOrder.map((id) => engine.viewFor(s, id)).toList();
      for (final v in views) {
        expect(v.letter, views.first.letter);
        expect(v.categories, views.first.categories);
        expect(v.accepted, views.first.accepted);
      }
    });

    test('winners appear only at the result', () {
      var s = _apply(
        engine.createInitialState(_setup(players: 2)),
        const StartScoring(),
      );
      s = _apply(s, const RecordScore(playerId: 'p0', accepted: 5));
      s = _apply(s, const RecordScore(playerId: 'p1', accepted: 1));

      expect(engine.viewFor(s, 'p0').winners, isNull);

      s = _apply(s, const FinishRound());
      expect(engine.viewFor(s, 'p1').winners, ['p0']);
    });
  });

  group('purity and serialisation', () {
    test('applyMove does not mutate what it was given', () {
      final s = engine.createInitialState(_setup());
      engine.applyMove(s, const StartScoring());
      expect(s.phase, CategoriesPhase.writing);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <CategoriesMove>[
        const StartScoring(),
        const RecordScore(playerId: 'p1', accepted: 3),
        const FinishRound(),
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

    test('views survive a JSON round trip', () {
      final s = engine.createInitialState(_setup());
      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.letter, view.letter);
      expect(back.categories, view.categories);
      expect(back.categoryCount, view.categoryCount);
    });
  });
}
