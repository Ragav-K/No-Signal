import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/scattergories/scattergories_engine.dart';
import 'package:no_signal/games/scattergories/scattergories_state.dart';

const engine = ScattergoriesEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 3, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

ScattergoriesState _apply(ScattergoriesState s, ScattergoriesMove m) {
  final outcome = engine.applyMove(s, m);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

/// Submit every player's sheet in seat order, using [answersFor] to build
/// each sheet from the round's categories. Returns the state once the round
/// has finished (reviewing, or done if it was the final round).
ScattergoriesState _submitAllForRound(
  ScattergoriesState s,
  List<String> Function(PlayerId id, List<String> categories) answersFor,
) {
  var state = s;
  while (state.phase == ScattergoriesPhase.writing) {
    final writer = state.currentWriter;
    state = _apply(
      state,
      SubmitAnswers(writer, answersFor(writer, state.categories)),
    );
  }
  return state;
}

void main() {
  group('dealing', () {
    test('needs at least two players', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        returnsNormally,
      );
    });

    test('the same seed and round deal the same letter and categories', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));

      expect(a.letter, b.letter);
      expect(a.categories, b.categories);
    });

    test('different seeds tend to deal different letters', () {
      final letters = {
        for (var seed = 0; seed < 40; seed++)
          engine.createInitialState(_setup(seed: seed)).letter,
      };
      expect(letters.length, greaterThan(5));
    });

    test('round 2 is dealt deterministically from seed + round too', () {
      ScattergoriesState dealRoundTwo(int seed) {
        var s = engine.createInitialState(_setup(seed: seed, players: 2));
        s = _submitAllForRound(s, (id, cats) => [for (final _ in cats) '']);
        s = _apply(s, const NextRound());
        return s;
      }

      final a = dealRoundTwo(11);
      final b = dealRoundTwo(11);

      expect(a.round, 2);
      expect(a.letter, b.letter);
      expect(a.categories, b.categories);
    });
  });

  group('illegal moves', () {
    test('cannot submit out of turn', () {
      final s = engine.createInitialState(_setup(players: 3));
      final notWriter = s.playerOrder.firstWhere(
        (id) => id != s.currentWriter,
      );

      expect(
        engine.applyMove(s, SubmitAnswers(notWriter, const [])),
        isA<MoveRejected<ScattergoriesState>>(),
      );
    });

    test('cannot submit twice', () {
      var s = engine.createInitialState(_setup(players: 3));
      final writer = s.currentWriter;
      s = _apply(s, SubmitAnswers(writer, const []));

      // Turn has moved on; the same player trying again is "not your turn"
      // in this engine's terms, which is exactly the guard we want.
      expect(
        engine.applyMove(s, SubmitAnswers(writer, const [])),
        isA<MoveRejected<ScattergoriesState>>(),
      );
    });

    test('cannot submit once the round is reviewing', () {
      var s = engine.createInitialState(_setup(players: 2));
      s = _submitAllForRound(s, (id, cats) => [for (final _ in cats) '']);
      expect(s.phase, ScattergoriesPhase.reviewing);

      expect(
        engine.applyMove(s, SubmitAnswers(s.playerOrder.first, const [])),
        isA<MoveRejected<ScattergoriesState>>(),
      );
    });

    test('cannot advance rounds while still writing', () {
      final s = engine.createInitialState(_setup(players: 3));
      expect(
        engine.applyMove(s, const NextRound()),
        isA<MoveRejected<ScattergoriesState>>(),
      );
    });

    test('cannot advance once the game is done', () {
      var s = engine.createInitialState(_setup(players: 2));
      for (var r = 0; r < ScattergoriesEngine.kTotalRounds; r++) {
        s = _submitAllForRound(s, (id, cats) => [for (final _ in cats) '']);
        s = _apply(s, const NextRound());
      }
      expect(s.phase, ScattergoriesPhase.done);

      expect(
        engine.applyMove(s, const NextRound()),
        isA<MoveRejected<ScattergoriesState>>(),
      );
    });
  });

  group('scoring', () {
    test('a unique non-blank answer scores one point', () {
      var s = engine.createInitialState(_setup(players: 2));
      final categories = s.categories;
      final p0 = s.playerOrder[0];
      final p1 = s.playerOrder[1];

      s = _apply(
        s,
        SubmitAnswers(p0, [for (final _ in categories) 'apple']),
      );
      s = _apply(
        s,
        SubmitAnswers(p1, [for (final _ in categories) 'banana']),
      );

      expect(s.phase, ScattergoriesPhase.reviewing);
      for (final id in [p0, p1]) {
        expect(s.lastRoundScores[id], categories.length);
      }
    });

    test('an exact duplicate (case and whitespace variants) scores zero '
        'for everyone who matched', () {
      var s = engine.createInitialState(_setup(players: 2));
      final categories = s.categories;
      final p0 = s.playerOrder[0];
      final p1 = s.playerOrder[1];

      s = _apply(s, SubmitAnswers(p0, [for (final _ in categories) 'Apple']));
      s = _apply(
        s,
        SubmitAnswers(p1, [for (final _ in categories) '  apple  ']),
      );

      expect(s.lastRoundScores[p0] ?? 0, 0);
      expect(s.lastRoundScores[p1] ?? 0, 0);
    });

    test('a blank answer never scores', () {
      var s = engine.createInitialState(_setup(players: 2));
      final categories = s.categories;
      final p0 = s.playerOrder[0];
      final p1 = s.playerOrder[1];

      s = _apply(s, SubmitAnswers(p0, [for (final _ in categories) '']));
      s = _apply(
        s,
        SubmitAnswers(p1, [for (final _ in categories) 'unique']),
      );

      expect(s.lastRoundScores[p0] ?? 0, 0);
      expect(s.lastRoundScores[p1], categories.length);
    });

    test('roundScores mirrors lastRoundScores once writing has finished', () {
      var s = engine.createInitialState(_setup(players: 2));
      expect(engine.roundScores(s), isEmpty);

      s = _submitAllForRound(
        s,
        (id, cats) => [for (final _ in cats) 'p$id-${cats.length}'],
      );
      expect(engine.roundScores(s), s.lastRoundScores);
      expect(engine.roundScores(s), isNotEmpty);
    });
  });

  group('rounds', () {
    test('advances to the next letter after NextRound', () {
      var s = engine.createInitialState(_setup(players: 2));
      final firstLetter = s.letter;
      final firstCategories = s.categories;

      s = _submitAllForRound(s, (id, cats) => [for (final _ in cats) '']);
      s = _apply(s, const NextRound());

      expect(s.round, 2);
      expect(s.phase, ScattergoriesPhase.writing);
      // Not guaranteed mathematically distinct, but true for this seed —
      // and if it weren't, the categories would still differ.
      expect(
        s.letter != firstLetter || s.categories != firstCategories,
        isTrue,
      );
    });

    test('the game ends after three rounds', () {
      var s = engine.createInitialState(_setup(players: 2));

      for (var r = 1; r <= ScattergoriesEngine.kTotalRounds; r++) {
        expect(s.round, r);
        s = _submitAllForRound(s, (id, cats) => [for (final _ in cats) '']);
        s = _apply(s, const NextRound());
      }

      expect(s.phase, ScattergoriesPhase.done);
      expect(engine.isComplete(s), isTrue);
    });

    test('accumulated scores across rounds sum each round\'s delta', () {
      var s = engine.createInitialState(_setup(players: 2));
      final p0 = s.playerOrder[0];
      final p1 = s.playerOrder[1];

      var expectedP0 = 0;
      var expectedP1 = 0;

      for (var r = 1; r <= ScattergoriesEngine.kTotalRounds; r++) {
        final categories = s.categories;
        s = _apply(
          s,
          SubmitAnswers(p0, [for (final _ in categories) 'r$r-unique-a']),
        );
        s = _apply(
          s,
          SubmitAnswers(p1, [for (final _ in categories) 'r$r-unique-b']),
        );

        expectedP0 += categories.length;
        expectedP1 += categories.length;

        expect(s.scores[p0], expectedP0);
        expect(s.scores[p1], expectedP1);

        s = _apply(s, const NextRound());
      }

      expect(s.phase, ScattergoriesPhase.done);
      expect(s.scores[p0], expectedP0);
      expect(s.scores[p1], expectedP1);
    });
  });

  group('viewFor (architecture rule #3)', () {
    test('no answers are visible to anyone while still writing', () {
      var s = engine.createInitialState(_setup(players: 3));
      final first = s.currentWriter;
      s = _apply(
        s,
        SubmitAnswers(first, [for (final _ in s.categories) 'secret']),
      );

      expect(s.phase, ScattergoriesPhase.writing);
      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).answers, isNull);
      }
    });

    test('answers are visible to everyone once reviewing', () {
      var s = engine.createInitialState(_setup(players: 2));
      s = _submitAllForRound(
        s,
        (id, cats) => [for (final _ in cats) 'answer-$id'],
      );

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.answers, isNotNull);
        expect(view.answers!.keys.toSet(), s.playerOrder.toSet());
      }
    });
  });

  group('purity and serialisation', () {
    test('applyMove does not mutate what it was given', () {
      final s = engine.createInitialState(_setup(players: 2));
      final writer = s.currentWriter;
      engine.applyMove(s, SubmitAnswers(writer, const ['x']));
      expect(s.phase, ScattergoriesPhase.writing);
      expect(s.answers, isEmpty);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <ScattergoriesMove>[
        const SubmitAnswers('p0', ['apple', 'ant']),
        const NextRound(),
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

    test('a view round-trips through JSON', () {
      var s = engine.createInitialState(_setup(players: 2));
      s = _submitAllForRound(
        s,
        (id, cats) => [for (final _ in cats) 'answer-$id'],
      );

      final view = engine.viewFor(s, s.playerOrder.first);
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.letter, view.letter);
      expect(back.categories, view.categories);
      expect(back.answers, view.answers);
      expect(back.scores, view.scores);
    });
  });
}
