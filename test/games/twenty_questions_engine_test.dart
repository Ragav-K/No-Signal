import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/secret_words.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/twenty_questions/twenty_questions_engine.dart';
import 'package:no_signal/games/twenty_questions/twenty_questions_state.dart';

const engine = TwentyQuestionsEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({
  int players = 4,
  int seed = 42,
  String? category,
  String? difficulty,
}) => GameSetup(
  players: _players(players),
  seed: seed,
  categoryId: category,
  difficulty: difficulty,
);

TwentyQuestionsState _apply(
  TwentyQuestionsState state,
  TwentyQuestionsMove move,
) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

TwentyQuestionsState _asking(TwentyQuestionsState state) =>
    _apply(state, const ConfirmSecret());

/// Finds a deal where a specific player is the knower.
TwentyQuestionsState _dealWithKnower(String wanted, {int players = 4}) {
  for (var seed = 0; seed < 500; seed++) {
    final s = engine.createInitialState(_setup(players: players, seed: seed));
    if (s.knowerId == wanted) return s;
  }
  fail('no seed produced $wanted as knower');
}

TwentyQuestionsState _useAllQuestions(TwentyQuestionsState state) {
  var s = state;
  for (var i = 0; i < TwentyQuestionsState.kQuestionLimit; i++) {
    s = _apply(s, const CountQuestion());
  }
  return s;
}

void main() {
  group('dealing', () {
    test('needs three players, not two', () {
      // Its mirror, Who Am I?, works with two. This one needs a *race*, so a
      // single guesser isn't a game.
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 3)),
        returnsNormally,
      );
    });

    test('exactly one knower, everyone else guesses', () {
      final s = engine.createInitialState(_setup(players: 5));

      expect(s.playerOrder, contains(s.knowerId));
      expect(s.guessers, hasLength(4));
      expect(s.guessers, isNot(contains(s.knowerId)));
    });

    test('starts with a bank word, not a custom one', () {
      final s = engine.createInitialState(_setup());

      expect(kSecretWords.map((w) => w.text), contains(s.secret));
      expect(s.isCustomSecret, isFalse);
    });

    test('starts with the full twenty questions', () {
      final s = engine.createInitialState(_setup());

      expect(s.questionsAsked, 0);
      expect(s.questionsRemaining, 20);
      expect(s.outOfQuestions, isFalse);
    });

    test('the knower rotates between deals', () {
      final knowers = {
        for (var seed = 0; seed < 60; seed++)
          engine.createInitialState(_setup(players: 4, seed: seed)).knowerId,
      };
      expect(knowers.length, 4);
    });

    test('the same seed deals an identical round', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));

      expect(a.knowerId, b.knowerId);
      expect(a.secret, b.secret);
    });

    test('honours category and difficulty, sharing the Step 4 bank', () {
      final easyAnimals = kSecretWords
          .where(
            (w) => w.categoryId == 'animal' && w.difficulty == Difficulty.easy,
          )
          .map((w) => w.text);

      for (var seed = 0; seed < 25; seed++) {
        final s = engine.createInitialState(
          _setup(seed: seed, category: 'animal', difficulty: 'easy'),
        );
        expect(easyAnimals, contains(s.secret));
      }
    });
  });

  group('the knower typing their own secret', () {
    test('replaces the generated word and flags itself as custom', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const SetOwnSecret('My landlord'));

      expect(s.secret, 'My landlord');
      expect(s.isCustomSecret, isTrue);
    });

    test('is trimmed', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const SetOwnSecret('   The hostel warden   '));

      expect(s.secret, 'The hostel warden');
    });

    test('cannot be blank or whitespace', () {
      final s = engine.createInitialState(_setup());

      expect(
        engine.applyMove(s, const SetOwnSecret('')),
        isA<MoveRejected<TwentyQuestionsState>>(),
      );
      expect(
        engine.applyMove(s, const SetOwnSecret('     ')),
        isA<MoveRejected<TwentyQuestionsState>>(),
      );
      expect(s.isCustomSecret, isFalse, reason: 'state untouched');
    });

    test('cannot be absurdly long', () {
      final s = engine.createInitialState(_setup());
      final tooLong = 'a' * (TwentyQuestionsEngine.kMaxSecretLength + 1);

      expect(
        engine.applyMove(s, SetOwnSecret(tooLong)),
        isA<MoveRejected<TwentyQuestionsState>>(),
      );

      final justFits = 'a' * TwentyQuestionsEngine.kMaxSecretLength;
      expect(_apply(s, SetOwnSecret(justFits)).secret, justFits);
    });

    test('can be changed repeatedly before the round starts', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const SetOwnSecret('First idea'));
      s = _apply(s, const SetOwnSecret('Better idea'));

      expect(s.secret, 'Better idea');
    });

    test('cannot be changed once the round has started', () {
      final s = _asking(engine.createInitialState(_setup()));

      expect(
        engine.applyMove(s, const SetOwnSecret('Too late')),
        isA<MoveRejected<TwentyQuestionsState>>(),
      );
    });

    test('a custom secret survives into the result', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _apply(s, const SetOwnSecret('The canteen chai'));
      s = _asking(s);
      s = _apply(s, const DeclareNobodyGuessed());

      expect(engine.viewFor(s, s.knowerId).revealedSecret, 'The canteen chai');
      expect(engine.viewFor(s, s.guessers.first).isCustomSecret, isTrue);
    });
  });

  group('the twenty-question ceiling', () {
    test('counts up to exactly twenty', () {
      final s = _useAllQuestions(_asking(engine.createInitialState(_setup())));

      expect(s.questionsAsked, 20);
      expect(s.questionsRemaining, 0);
      expect(s.outOfQuestions, isTrue);
    });

    test('the twenty-first question is refused', () {
      final s = _useAllQuestions(_asking(engine.createInitialState(_setup())));

      // Letting it drift to 21 would quietly remove the only pressure the
      // guessers are under.
      expect(
        engine.applyMove(s, const CountQuestion()),
        isA<MoveRejected<TwentyQuestionsState>>(),
      );
      expect(s.questionsAsked, 20);
    });

    test('a miscount can still be undone at the ceiling', () {
      var s = _useAllQuestions(_asking(engine.createInitialState(_setup())));
      s = _apply(s, const UncountQuestion());

      expect(s.questionsAsked, 19);
      expect(s.outOfQuestions, isFalse);
      // And counting works again afterwards.
      expect(_apply(s, const CountQuestion()).questionsAsked, 20);
    });

    test('cannot be undone below zero', () {
      final s = _asking(engine.createInitialState(_setup()));

      expect(
        engine.applyMove(s, const UncountQuestion()),
        isA<MoveRejected<TwentyQuestionsState>>(),
      );
    });

    test('a winner can still be declared after all twenty are used', () {
      // The table gets a final guess once the questions run out.
      final s = _useAllQuestions(_asking(_dealWithKnower('p2')));
      final won = _apply(s, const DeclareWinner('p0'));

      expect(won.winnerId, 'p0');
      expect(won.phase, TwentyQuestionsPhase.result);
    });
  });

  group('ending the round', () {
    test('declaring a winner ends it', () {
      final s = _apply(
        _asking(_dealWithKnower('p2')),
        const DeclareWinner('p1'),
      );

      expect(s.phase, TwentyQuestionsPhase.result);
      expect(s.winnerId, 'p1');
      expect(s.nobodyGuessed, isFalse);
      expect(engine.isComplete(s), isTrue);
    });

    test('declaring nobody guessed ends it', () {
      final s = _apply(
        _asking(_dealWithKnower('p2')),
        const DeclareNobodyGuessed(),
      );

      expect(s.phase, TwentyQuestionsPhase.result);
      expect(s.winnerId, isNull);
      expect(s.nobodyGuessed, isTrue);
    });

    test('the knower cannot win their own round', () {
      final s = _asking(_dealWithKnower('p2'));

      expect(
        engine.applyMove(s, const DeclareWinner('p2')),
        isA<MoveRejected<TwentyQuestionsState>>(),
      );
    });

    test('an unknown winner is rejected', () {
      final s = _asking(_dealWithKnower('p2'));

      expect(
        engine.applyMove(s, const DeclareWinner('ghost')),
        isA<MoveRejected<TwentyQuestionsState>>(),
      );
    });

    test('moves after the result are rejected', () {
      final done = _apply(
        _asking(_dealWithKnower('p2')),
        const DeclareNobodyGuessed(),
      );

      for (final move in <TwentyQuestionsMove>[
        const CountQuestion(),
        const UncountQuestion(),
        const DeclareWinner('p0'),
        const DeclareNobodyGuessed(),
        const ConfirmSecret(),
        const SetOwnSecret('nope'),
      ]) {
        expect(
          engine.applyMove(done, move),
          isA<MoveRejected<TwentyQuestionsState>>(),
          reason: '${move.runtimeType} should be refused after the result',
        );
      }
    });
  });

  group('scoring', () {
    test('no score before the round is over', () {
      expect(engine.roundScores(_asking(_dealWithKnower('p2'))), isEmpty);
    });

    test('the first correct guesser scores', () {
      final s = _apply(
        _asking(_dealWithKnower('p2')),
        const DeclareWinner('p1'),
      );

      expect(engine.roundScores(s), {'p1': TwentyQuestionsEngine.kGuesserWin});
    });

    test('the knower scores when nobody gets it', () {
      final s = _apply(
        _useAllQuestions(_asking(_dealWithKnower('p2'))),
        const DeclareNobodyGuessed(),
      );

      expect(engine.roundScores(s), {'p2': TwentyQuestionsEngine.kKnowerWin});
    });

    test('only the winner scores, not the other guessers', () {
      final s = _apply(
        _asking(_dealWithKnower('p2')),
        const DeclareWinner('p1'),
      );
      final scores = engine.roundScores(s);

      expect(scores.keys, ['p1']);
      expect(scores.containsKey('p0'), isFalse);
      expect(scores.containsKey('p3'), isFalse);
    });

    test('question count does not change the payout', () {
      final quick = _apply(
        _asking(_dealWithKnower('p2')),
        const DeclareWinner('p1'),
      );
      final slow = _apply(
        _useAllQuestions(_asking(_dealWithKnower('p2'))),
        const DeclareWinner('p1'),
      );

      expect(engine.roundScores(quick), engine.roundScores(slow));
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('only the knower is handed the secret', () {
      final dealt = engine.createInitialState(_setup(players: 4));

      for (final s in [dealt, _asking(dealt)]) {
        expect(engine.viewFor(s, s.knowerId).secret, s.secret);

        for (final id in s.guessers) {
          final view = engine.viewFor(s, id);
          expect(view.youAreTheKnower, isFalse);
          expect(view.secret, isNull);
          expect(view.revealedSecret, isNull);
        }
      }
    });

    test('a typed secret is filtered exactly like a generated one', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _apply(s, const SetOwnSecret('My flatmate Arun'));
      s = _asking(s);

      for (final id in s.guessers) {
        expect(engine.viewFor(s, id).secret, isNull);
      }
      expect(engine.viewFor(s, s.knowerId).secret, 'My flatmate Arun');
    });

    test('who the knower is, and whether it is custom, are public', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _apply(s, const SetOwnSecret('A running joke'));

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.knowerId, s.knowerId);
        expect(view.isCustomSecret, isTrue);
      }
    });

    test('the counter and remaining questions are public', () {
      var s = _asking(engine.createInitialState(_setup(players: 4)));
      s = _apply(s, const CountQuestion());
      s = _apply(s, const CountQuestion());
      s = _apply(s, const CountQuestion());

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.questionsAsked, 3);
        expect(view.questionsRemaining, 17);
        expect(view.questionLimit, 20);
      }
    });

    test('the result reveals the secret to everyone', () {
      final s = _apply(
        _asking(_dealWithKnower('p2')),
        const DeclareNobodyGuessed(),
      );

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.revealedSecret, s.secret);
        expect(view.nobodyGuessed, isTrue);
      }
    });
  });

  group('purity', () {
    test('applyMove does not mutate the state it was given', () {
      final original = _asking(engine.createInitialState(_setup()));

      engine.applyMove(original, const CountQuestion());
      engine.applyMove(original, const DeclareNobodyGuessed());

      expect(original.questionsAsked, 0);
      expect(original.phase, TwentyQuestionsPhase.asking);
      expect(original.winnerId, isNull);
    });

    test('a rejected move changes nothing', () {
      final s = engine.createInitialState(_setup());
      final outcome = engine.applyMove(s, const SetOwnSecret('  '));

      expect(outcome, isA<MoveRejected<TwentyQuestionsState>>());
      expect(s.isCustomSecret, isFalse);
      expect(s.phase, TwentyQuestionsPhase.reveal);
    });
  });

  group('serialisation (needed in Step 8)', () {
    test('moves survive a JSON round trip', () {
      final moves = <TwentyQuestionsMove>[
        const SetOwnSecret('The night watchman'),
        const ConfirmSecret(),
        const CountQuestion(),
        const UncountQuestion(),
        const DeclareWinner('p1'),
        const DeclareNobodyGuessed(),
      ];

      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is rejected loudly', () {
      expect(
        () => engine.moveFromJson({'type': 'nonsense'}),
        throwsArgumentError,
      );
    });

    test("a guesser's view round-trips with the secret still absent", () {
      final s = _asking(engine.createInitialState(_setup(players: 4)));
      final view = engine.viewFor(s, s.guessers.first);
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.secret, isNull);
      expect(back.youAreTheKnower, isFalse);
      expect(back.questionsRemaining, 20);
    });

    test("the knower's view round-trips with the secret intact", () {
      final s = engine.createInitialState(_setup(players: 4));
      final view = engine.viewFor(s, s.knowerId);
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.secret, view.secret);
      expect(back.youAreTheKnower, isTrue);
    });
  });
}
