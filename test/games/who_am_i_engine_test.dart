import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/secret_words.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/who_am_i/who_am_i_engine.dart';
import 'package:no_signal/games/who_am_i/who_am_i_state.dart';

const engine = WhoAmIEngine();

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

WhoAmIState _apply(WhoAmIState state, WhoAmIMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

WhoAmIState _asking(WhoAmIState state) =>
    _apply(state, const ConfirmSecretSeen());

void main() {
  group('dealing', () {
    test('works with two players', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );

      final s = engine.createInitialState(_setup(players: 2));
      expect(s.playerOrder, hasLength(2));
      expect(s.knowers, hasLength(1));
    });

    test('exactly one guesser, and everyone else knows', () {
      final s = engine.createInitialState(_setup(players: 5));

      expect(s.playerOrder, contains(s.guesserId));
      expect(s.knowers, hasLength(4));
      expect(s.knowers, isNot(contains(s.guesserId)));
    });

    test('the secret comes from the bank', () {
      for (var seed = 0; seed < 30; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(kSecretWords.map((w) => w.text), contains(s.secret));
      }
    });

    test('the guesser rotates between deals', () {
      final guessers = {
        for (var seed = 0; seed < 60; seed++)
          engine.createInitialState(_setup(players: 4, seed: seed)).guesserId,
      };
      expect(guessers.length, 4);
    });

    test('the same seed deals an identical round', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));

      expect(a.guesserId, b.guesserId);
      expect(a.secret, b.secret);
    });

    test('honours a chosen category', () {
      final animals = kSecretWords
          .where((w) => w.categoryId == 'animal')
          .map((w) => w.text);

      for (var seed = 0; seed < 25; seed++) {
        final s = engine.createInitialState(
          _setup(seed: seed, category: 'animal'),
        );
        expect(animals, contains(s.secret));
      }
    });

    test('honours a chosen difficulty', () {
      final easy = kSecretWords
          .where((w) => w.difficulty == Difficulty.easy)
          .map((w) => w.text);

      for (var seed = 0; seed < 25; seed++) {
        final s = engine.createInitialState(
          _setup(seed: seed, difficulty: 'easy'),
        );
        expect(easy, contains(s.secret));
      }
    });

    test('combines category and difficulty', () {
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

    test('an impossible filter still deals a word rather than failing', () {
      // Nothing in the bank is a hard movie... but a party must not stall.
      final s = engine.createInitialState(
        _setup(seed: 3, category: 'nonexistent', difficulty: 'hard'),
      );
      expect(s.secret, isNotEmpty);
    });
  });

  group('phase flow', () {
    test('reveal -> asking -> result', () {
      var s = engine.createInitialState(_setup());
      expect(s.phase, WhoAmIPhase.reveal);
      expect(s.secretSeen, isFalse);

      s = _apply(s, const ConfirmSecretSeen());
      expect(s.phase, WhoAmIPhase.asking);
      expect(s.secretSeen, isTrue);

      s = _apply(s, const FinishRound(guesserWon: true));
      expect(s.phase, WhoAmIPhase.result);
      expect(engine.isComplete(s), isTrue);
    });

    test('moves out of phase are rejected', () {
      final fresh = engine.createInitialState(_setup());

      expect(
        engine.applyMove(fresh, const CountQuestion()),
        isA<MoveRejected<WhoAmIState>>(),
      );
      expect(
        engine.applyMove(fresh, const FinishRound(guesserWon: true)),
        isA<MoveRejected<WhoAmIState>>(),
      );

      final done = _apply(_asking(fresh), const FinishRound(guesserWon: false));
      expect(
        engine.applyMove(done, const CountQuestion()),
        isA<MoveRejected<WhoAmIState>>(),
      );
      expect(
        engine.applyMove(done, const ConfirmSecretSeen()),
        isA<MoveRejected<WhoAmIState>>(),
      );
    });
  });

  group('the question counter', () {
    test('counts up', () {
      var s = _asking(engine.createInitialState(_setup()));
      expect(s.questionsAsked, 0);

      for (var i = 0; i < 7; i++) {
        s = _apply(s, const CountQuestion());
      }
      expect(s.questionsAsked, 7);
    });

    test('has no upper limit', () {
      var s = _asking(engine.createInitialState(_setup()));
      for (var i = 0; i < 60; i++) {
        s = _apply(s, const CountQuestion());
      }
      // Who Am I? is untimed and uncapped by design; 20 Questions is the one
      // with a ceiling.
      expect(s.questionsAsked, 60);
    });

    test('a miscount can be undone', () {
      var s = _asking(engine.createInitialState(_setup()));
      s = _apply(s, const CountQuestion());
      s = _apply(s, const CountQuestion());
      s = _apply(s, const UncountQuestion());

      expect(s.questionsAsked, 1);
    });

    test('cannot be undone below zero', () {
      final s = _asking(engine.createInitialState(_setup()));

      expect(
        engine.applyMove(s, const UncountQuestion()),
        isA<MoveRejected<WhoAmIState>>(),
      );
      expect(s.questionsAsked, 0);
    });
  });

  group('scoring', () {
    test('no score before the round is over', () {
      final s = _asking(engine.createInitialState(_setup()));
      expect(engine.roundScores(s), isEmpty);
    });

    test('the guesser scores when they get it', () {
      final base = engine.createInitialState(_setup(players: 4));
      final s = _apply(_asking(base), const FinishRound(guesserWon: true));

      expect(engine.roundScores(s), {base.guesserId: WhoAmIEngine.kGuesserWin});
    });

    test('everyone else scores when the guesser gives up', () {
      final base = engine.createInitialState(_setup(players: 4));
      final s = _apply(_asking(base), const FinishRound(guesserWon: false));

      expect(engine.roundScores(s), {
        for (final id in base.knowers) id: WhoAmIEngine.kKnowerWin,
      });
      expect(engine.roundScores(s).containsKey(base.guesserId), isFalse);
    });

    test('scoring is unaffected by how many questions were asked', () {
      final base = engine.createInitialState(_setup(players: 4));
      var quick = _asking(base);
      quick = _apply(quick, const FinishRound(guesserWon: true));

      var slow = _asking(base);
      for (var i = 0; i < 30; i++) {
        slow = _apply(slow, const CountQuestion());
      }
      slow = _apply(slow, const FinishRound(guesserWon: true));

      // The counter is social pressure, not a scoring input.
      expect(engine.roundScores(quick), engine.roundScores(slow));
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('the guesser is never handed the secret', () {
      final dealt = engine.createInitialState(_setup(players: 4));

      for (final s in [dealt, _asking(dealt)]) {
        final view = engine.viewFor(s, s.guesserId);
        expect(view.youAreTheGuesser, isTrue);
        expect(view.secret, isNull);
        expect(view.revealedSecret, isNull);
      }
    });

    test('everyone else is handed the secret', () {
      final s = engine.createInitialState(_setup(players: 4));

      for (final id in s.knowers) {
        final view = engine.viewFor(s, id);
        expect(view.youAreTheGuesser, isFalse);
        expect(view.secret, s.secret);
      }
    });

    test('who is guessing is public, including to the guesser', () {
      final s = engine.createInitialState(_setup(players: 4));

      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).guesserId, s.guesserId);
      }
    });

    test('the counter is visible to everyone', () {
      var s = _asking(engine.createInitialState(_setup(players: 4)));
      s = _apply(s, const CountQuestion());
      s = _apply(s, const CountQuestion());

      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).questionsAsked, 2);
      }
    });

    test('the result reveals the secret to the guesser too', () {
      final base = engine.createInitialState(_setup(players: 4));
      final s = _apply(_asking(base), const FinishRound(guesserWon: false));

      final guesserView = engine.viewFor(s, s.guesserId);
      expect(guesserView.revealedSecret, s.secret);
      expect(guesserView.guesserWon, isFalse);

      // Still null in the "your secret" slot — the guesser never *held* it.
      expect(guesserView.secret, isNull);
    });
  });

  group('purity', () {
    test('applyMove does not mutate the state it was given', () {
      final original = _asking(engine.createInitialState(_setup()));

      engine.applyMove(original, const CountQuestion());

      expect(original.questionsAsked, 0);
      expect(original.phase, WhoAmIPhase.asking);
    });

    test('a rejected move changes nothing', () {
      final s = engine.createInitialState(_setup());
      final outcome = engine.applyMove(s, const CountQuestion());

      expect(outcome, isA<MoveRejected<WhoAmIState>>());
      expect(s.phase, WhoAmIPhase.reveal);
      expect(s.questionsAsked, 0);
    });
  });

  group('serialisation (needed in Step 8)', () {
    test('moves survive a JSON round trip', () {
      final moves = <WhoAmIMove>[
        const ConfirmSecretSeen(),
        const CountQuestion(),
        const UncountQuestion(),
        const FinishRound(guesserWon: true),
        const FinishRound(guesserWon: false),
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
      final s = engine.createInitialState(_setup(players: 4));
      final view = engine.viewFor(s, s.guesserId);
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.youAreTheGuesser, isTrue);
      expect(back.secret, isNull);
      expect(back.guesserId, view.guesserId);
    });

    test("a knower's view round-trips with the secret intact", () {
      final s = engine.createInitialState(_setup(players: 4));
      final view = engine.viewFor(s, s.knowers.first);
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.secret, view.secret);
      expect(back.youAreTheGuesser, isFalse);
    });
  });
}
