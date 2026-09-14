import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/secret_words.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/charades/charades_engine.dart';
import 'package:no_signal/games/charades/charades_state.dart';

const engine = CharadesEngine();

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

CharadesState _apply(CharadesState s, CharadesMove m) {
  final outcome = engine.applyMove(s, m);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

CharadesState _playing(CharadesState s) => _apply(s, const StartPlaying());

void main() {
  group('dealing', () {
    test('works with two players', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        returnsNormally,
      );
    });

    test('deals a word from the bank and a holder', () {
      final s = engine.createInitialState(_setup());

      expect(kSecretWords.map((w) => w.text), contains(s.currentWord));
      expect(s.playerOrder, contains(s.holderId));
      expect(s.phase, CharadesPhase.ready);
      expect(s.calls, isEmpty);
    });

    test('the holder rotates between rounds', () {
      final holders = {
        for (var seed = 0; seed < 60; seed++)
          engine.createInitialState(_setup(players: 4, seed: seed)).holderId,
      };
      expect(holders.length, 4);
    });

    test('honours category and difficulty', () {
      final easyAnimals = kSecretWords
          .where(
            (w) => w.categoryId == 'animal' && w.difficulty == Difficulty.easy,
          )
          .map((w) => w.text);

      for (var seed = 0; seed < 20; seed++) {
        final s = engine.createInitialState(
          _setup(seed: seed, category: 'animal', difficulty: 'easy'),
        );
        expect(easyAnimals, contains(s.currentWord));
      }
    });

    test('the same seed deals the same round', () {
      final a = engine.createInitialState(_setup(seed: 8));
      final b = engine.createInitialState(_setup(seed: 8));

      expect(a.holderId, b.holderId);
      expect(a.currentWord, b.currentWord);
    });
  });

  group('calling words', () {
    test('a correct call is recorded and the word changes', () {
      var s = _playing(engine.createInitialState(_setup()));
      final first = s.currentWord;

      s = _apply(s, const MarkCorrect());

      expect(s.calls.single.word, first);
      expect(s.calls.single.correct, isTrue);
      expect(s.currentWord, isNot(first));
      expect(s.correctCount, 1);
      expect(s.passedCount, 0);
    });

    test('a pass is recorded too', () {
      var s = _playing(engine.createInitialState(_setup()));
      final first = s.currentWord;

      s = _apply(s, const MarkPassed());

      expect(s.calls.single.word, first);
      expect(s.calls.single.correct, isFalse);
      expect(s.correctCount, 0);
      expect(s.passedCount, 1);
    });

    test('calls keep their order', () {
      var s = _playing(engine.createInitialState(_setup()));
      s = _apply(s, const MarkCorrect());
      s = _apply(s, const MarkPassed());
      s = _apply(s, const MarkCorrect());

      expect(s.calls.map((c) => c.correct).toList(), [true, false, true]);
    });

    test('words do not repeat until the deck runs out', () {
      var s = _playing(engine.createInitialState(_setup()));
      final seen = <String>{s.currentWord};

      for (var i = 0; i < 40; i++) {
        s = _apply(s, const MarkCorrect());
        expect(
          seen.add(s.currentWord),
          isTrue,
          reason: '"${s.currentWord}" came round twice',
        );
      }
    });

    test('an exhausted deck reshuffles rather than stalling', () {
      var s = _playing(engine.createInitialState(_setup()));

      // Burn the whole bank and keep going.
      for (var i = 0; i < kSecretWords.length + 10; i++) {
        s = _apply(s, const MarkCorrect());
        expect(s.currentWord, isNotEmpty);
      }
      expect(s.calls.length, kSecretWords.length + 10);
    });

    test('calls are refused outside the playing phase', () {
      final fresh = engine.createInitialState(_setup());

      expect(
        engine.applyMove(fresh, const MarkCorrect()),
        isA<MoveRejected<CharadesState>>(),
      );

      final done = _apply(_playing(fresh), const EndRound());
      expect(
        engine.applyMove(done, const MarkPassed()),
        isA<MoveRejected<CharadesState>>(),
      );
      expect(
        engine.applyMove(done, const EndRound()),
        isA<MoveRejected<CharadesState>>(),
      );
    });
  });

  group('scoring', () {
    test('no score until the round ends', () {
      var s = _playing(engine.createInitialState(_setup()));
      s = _apply(s, const MarkCorrect());
      expect(engine.roundScores(s), isEmpty);
    });

    test('the holder scores one per correct word', () {
      var s = _playing(engine.createInitialState(_setup()));
      final holder = s.holderId;

      s = _apply(s, const MarkCorrect());
      s = _apply(s, const MarkCorrect());
      s = _apply(s, const MarkPassed());
      s = _apply(s, const MarkCorrect());
      s = _apply(s, const EndRound());

      expect(engine.roundScores(s), {holder: 3 * CharadesEngine.kPerCorrect});
    });

    test('passes are worth nothing, and an all-pass round scores nobody', () {
      var s = _playing(engine.createInitialState(_setup()));
      s = _apply(s, const MarkPassed());
      s = _apply(s, const MarkPassed());
      s = _apply(s, const EndRound());

      expect(engine.roundScores(s), isEmpty);
    });
  });

  group('views', () {
    test(
      'the word is public — the holder is blocked by geometry, not code',
      () {
        // The screen faces away from the holder at their own forehead. This is
        // the one secret in the app that software is not responsible for.
        final s = engine.createInitialState(_setup(players: 4));

        for (final id in s.playerOrder) {
          expect(engine.viewFor(s, id).currentWord, s.currentWord);
        }
        expect(engine.viewFor(s, s.holderId).youAreHolding, isTrue);
      },
    );

    test('the call list appears only at the result', () {
      var s = _playing(engine.createInitialState(_setup()));
      s = _apply(s, const MarkCorrect());

      expect(engine.viewFor(s, 'p0').calls, isNull);

      s = _apply(s, const EndRound());
      expect(engine.viewFor(s, 'p0').calls, hasLength(1));
    });
  });

  group('purity and serialisation', () {
    test('applyMove does not mutate what it was given', () {
      final s = _playing(engine.createInitialState(_setup()));
      engine.applyMove(s, const MarkCorrect());

      expect(s.calls, isEmpty);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <CharadesMove>[
        const StartPlaying(),
        const MarkCorrect(),
        const MarkPassed(),
        const EndRound(),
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

    test('a result view round-trips with its calls', () {
      var s = _playing(engine.createInitialState(_setup()));
      s = _apply(s, const MarkCorrect());
      s = _apply(s, const MarkPassed());
      s = _apply(s, const EndRound());

      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.calls, hasLength(2));
      expect(back.calls!.first.word, view.calls!.first.word);
      expect(back.calls!.first.correct, isTrue);
      expect(back.correctCount, 1);
      expect(back.passedCount, 1);
    });
  });
}
