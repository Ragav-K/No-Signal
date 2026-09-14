import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/secret_words.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/pictionary/pictionary_engine.dart';
import 'package:no_signal/games/pictionary/pictionary_state.dart';

const engine = PictionaryEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42, String? category}) =>
    GameSetup(players: _players(players), seed: seed, categoryId: category);

PictionaryState _apply(PictionaryState s, PictionaryMove m) {
  final outcome = engine.applyMove(s, m);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

PictionaryState _drawing(PictionaryState s) => _apply(s, const StartDrawing());

/// A deal where a specific player holds the pen.
PictionaryState _dealWithDrawer(String wanted, {int players = 4}) {
  for (var seed = 0; seed < 500; seed++) {
    final s = engine.createInitialState(_setup(players: players, seed: seed));
    if (s.drawerId == wanted) return s;
  }
  fail('no seed produced $wanted as drawer');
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

    test('one drawer, everyone else guessing', () {
      final s = engine.createInitialState(_setup(players: 5));

      expect(s.playerOrder, contains(s.drawerId));
      expect(s.guessers, hasLength(4));
      expect(s.guessers, isNot(contains(s.drawerId)));
    });

    test('the word comes from the bank', () {
      for (var seed = 0; seed < 25; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(kSecretWords.map((w) => w.text), contains(s.word));
      }
    });

    test('the drawer rotates', () {
      final drawers = {
        for (var seed = 0; seed < 60; seed++)
          engine.createInitialState(_setup(players: 4, seed: seed)).drawerId,
      };
      expect(drawers.length, 4);
    });

    test('the same seed deals the same round', () {
      final a = engine.createInitialState(_setup(seed: 12));
      final b = engine.createInitialState(_setup(seed: 12));

      expect(a.drawerId, b.drawerId);
      expect(a.word, b.word);
    });
  });

  group('phase flow', () {
    test('reveal -> drawing -> result', () {
      var s = engine.createInitialState(_setup());
      expect(s.phase, PictionaryPhase.reveal);

      s = _apply(s, const StartDrawing());
      expect(s.phase, PictionaryPhase.drawing);

      s = _apply(s, const GiveUp());
      expect(s.phase, PictionaryPhase.result);
      expect(engine.isComplete(s), isTrue);
    });

    test('cannot declare a guesser before drawing starts', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const DeclareGuesser('p1')),
        isA<MoveRejected<PictionaryState>>(),
      );
    });

    test('the drawer cannot win their own round', () {
      final s = _drawing(_dealWithDrawer('p2'));
      expect(
        engine.applyMove(s, const DeclareGuesser('p2')),
        isA<MoveRejected<PictionaryState>>(),
      );
    });

    test('an unknown guesser is rejected', () {
      final s = _drawing(_dealWithDrawer('p2'));
      expect(
        engine.applyMove(s, const DeclareGuesser('ghost')),
        isA<MoveRejected<PictionaryState>>(),
      );
    });

    test('moves after the result are rejected', () {
      final done = _apply(_drawing(_dealWithDrawer('p2')), const GiveUp());

      for (final m in <PictionaryMove>[
        const StartDrawing(),
        const DeclareGuesser('p0'),
        const GiveUp(),
      ]) {
        expect(engine.applyMove(done, m), isA<MoveRejected<PictionaryState>>());
      }
    });
  });

  group('scoring', () {
    test('no score before the round ends', () {
      expect(engine.roundScores(_drawing(_dealWithDrawer('p2'))), isEmpty);
    });

    test('the guesser and the drawer both score', () {
      final s = _apply(
        _drawing(_dealWithDrawer('p2')),
        const DeclareGuesser('p1'),
      );

      expect(engine.roundScores(s), {
        'p1': PictionaryEngine.kGuesserWin,
        'p2': PictionaryEngine.kDrawerWin,
      });
    });

    test('the drawer scores less than the guesser', () {
      // But more than nothing — a drawer who gains nothing from being
      // understood has no reason to draw well.
      expect(
        PictionaryEngine.kDrawerWin,
        lessThan(PictionaryEngine.kGuesserWin),
      );
      expect(PictionaryEngine.kDrawerWin, greaterThan(0));
    });

    test('giving up scores nobody, not even the drawer', () {
      final s = _apply(_drawing(_dealWithDrawer('p2')), const GiveUp());
      expect(engine.roundScores(s), isEmpty);
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('only the drawer is handed the word', () {
      final dealt = engine.createInitialState(_setup(players: 4));

      for (final s in [dealt, _drawing(dealt)]) {
        expect(engine.viewFor(s, s.drawerId).word, s.word);
        expect(engine.viewFor(s, s.drawerId).youAreDrawing, isTrue);

        for (final id in s.guessers) {
          final view = engine.viewFor(s, id);
          expect(view.word, isNull);
          expect(view.revealedWord, isNull);
          expect(view.youAreDrawing, isFalse);
        }
      }
    });

    test('who is drawing is public', () {
      final s = engine.createInitialState(_setup(players: 4));
      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).drawerId, s.drawerId);
      }
    });

    test('the word is revealed to everyone at the end', () {
      final s = _apply(
        _drawing(_dealWithDrawer('p2')),
        const DeclareGuesser('p0'),
      );

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.revealedWord, s.word);
        expect(view.winnerId, 'p0');
        expect(view.nobodyGuessed, isFalse);
      }
    });

    test('giving up still reveals the word', () {
      final s = _apply(_drawing(_dealWithDrawer('p2')), const GiveUp());
      final view = engine.viewFor(s, 'p0');

      expect(view.revealedWord, s.word);
      expect(view.nobodyGuessed, isTrue);
    });
  });

  group('purity and serialisation', () {
    test('applyMove does not mutate what it was given', () {
      final s = engine.createInitialState(_setup());
      engine.applyMove(s, const StartDrawing());
      expect(s.phase, PictionaryPhase.reveal);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <PictionaryMove>[
        const StartDrawing(),
        const DeclareGuesser('p1'),
        const GiveUp(),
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

    test('a guesser view round-trips with the word still hidden', () {
      final s = engine.createInitialState(_setup(players: 4));
      final back = engine.viewFromJson(
        engine.viewToJson(engine.viewFor(s, s.guessers.first)),
      );

      expect(back.word, isNull);
      expect(back.youAreDrawing, isFalse);
      expect(back.drawerId, s.drawerId);
    });
  });
}
