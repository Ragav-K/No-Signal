import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/round_prompts.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/wavelength/wavelength_engine.dart';
import 'package:no_signal/games/wavelength/wavelength_state.dart';

const engine = WavelengthEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

WavelengthState _apply(WavelengthState s, WavelengthMove m) {
  final outcome = engine.applyMove(s, m);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

/// Drives to the guessing phase.
WavelengthState _guessing(WavelengthState s) => _apply(s, const ClueGiven());

/// A deal whose target sits at a known-ish spot, so bands can be tested.
WavelengthState _dealWithTarget(int wanted) {
  for (var seed = 0; seed < 2000; seed++) {
    final s = engine.createInitialState(_setup(seed: seed));
    if (s.target == wanted) return s;
  }
  fail('no seed produced target $wanted');
}

void main() {
  group('dealing', () {
    test('needs three players', () {
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        throwsArgumentError,
      );
    });

    test('deals a spectrum from the bank, in either orientation', () {
      final poles = {
        for (final s in kSpectrums) ...[s.left, s.right],
      };

      for (var seed = 0; seed < 40; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(poles, contains(s.leftPole));
        expect(poles, contains(s.rightPole));
        expect(s.leftPole, isNot(s.rightPole));
      }
    });

    test('the poles get flipped sometimes', () {
      // Otherwise a spectrum seen twice in an evening feels identical.
      var flipped = false;
      var unflipped = false;
      for (var seed = 0; seed < 60; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        final match = kSpectrums.firstWhere(
          (sp) =>
              (sp.left == s.leftPole && sp.right == s.rightPole) ||
              (sp.right == s.leftPole && sp.left == s.rightPole),
        );
        if (match.left == s.leftPole) {
          unflipped = true;
        } else {
          flipped = true;
        }
      }
      expect(flipped && unflipped, isTrue);
    });

    test('the target never lands on the rails', () {
      // A target at 2 is unfair rather than hard — the clue-giver can only say
      // "the most extreme thing", and everyone guesses the end anyway.
      for (var seed = 0; seed < 300; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(s.target, greaterThanOrEqualTo(WavelengthEngine.kEdgeMargin));
        expect(s.target, lessThanOrEqualTo(100 - WavelengthEngine.kEdgeMargin));
      }
    });

    test('the clue-giver rotates', () {
      final givers = {
        for (var seed = 0; seed < 60; seed++)
          engine.createInitialState(_setup(players: 4, seed: seed)).clueGiverId,
      };
      expect(givers.length, 4);
    });

    test('the same seed deals the same round', () {
      final a = engine.createInitialState(_setup(seed: 11));
      final b = engine.createInitialState(_setup(seed: 11));

      expect(a.target, b.target);
      expect(a.clueGiverId, b.clueGiverId);
      expect(a.leftPole, b.leftPole);
    });
  });

  group('the hidden target (architecture rule #3)', () {
    test('only the clue-giver sees the target', () {
      final s = engine.createInitialState(_setup(players: 4));

      expect(engine.viewFor(s, s.clueGiverId).target, s.target);
      expect(engine.viewFor(s, s.clueGiverId).youAreClueGiver, isTrue);

      for (final id in s.playerOrder.where((i) => i != s.clueGiverId)) {
        final view = engine.viewFor(s, id);
        expect(view.target, isNull);
        expect(view.youAreClueGiver, isFalse);
      }
    });

    test('the target stays hidden while the group guesses', () {
      // The guessing screen sits face-up on the table, so this matters.
      final s = _guessing(engine.createInitialState(_setup(players: 4)));

      for (final id in s.playerOrder.where((i) => i != s.clueGiverId)) {
        expect(engine.viewFor(s, id).target, isNull);
        expect(engine.viewFor(s, id).revealedTarget, isNull);
      }
    });

    test('the spectrum is public', () {
      final s = engine.createInitialState(_setup(players: 4));
      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).leftPole, s.leftPole);
        expect(engine.viewFor(s, id).rightPole, s.rightPole);
      }
    });

    test('everyone sees the target at the reveal', () {
      var s = _guessing(engine.createInitialState(_setup(players: 4)));
      s = _apply(s, SubmitGuess(s.target));

      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).revealedTarget, s.target);
      }
    });
  });

  group('phase flow', () {
    test('clue -> guessing -> result', () {
      var s = engine.createInitialState(_setup());
      expect(s.phase, WavelengthPhase.clue);

      s = _apply(s, const ClueGiven());
      expect(s.phase, WavelengthPhase.guessing);

      s = _apply(s, const SubmitGuess(50));
      expect(s.phase, WavelengthPhase.result);
      expect(engine.isComplete(s), isTrue);
    });

    test('cannot guess before the clue is given', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const SubmitGuess(50)),
        isA<MoveRejected<WavelengthState>>(),
      );
    });

    test('cannot give the clue twice', () {
      final s = _guessing(engine.createInitialState(_setup()));
      expect(
        engine.applyMove(s, const ClueGiven()),
        isA<MoveRejected<WavelengthState>>(),
      );
    });

    test('a guess off the dial is rejected', () {
      final s = _guessing(engine.createInitialState(_setup()));

      expect(
        engine.applyMove(s, const SubmitGuess(-1)),
        isA<MoveRejected<WavelengthState>>(),
      );
      expect(
        engine.applyMove(s, const SubmitGuess(101)),
        isA<MoveRejected<WavelengthState>>(),
      );
      // The ends themselves are legal.
      expect(_apply(s, const SubmitGuess(0)).guess, 0);
      expect(
        _apply(
          _guessing(engine.createInitialState(_setup())),
          const SubmitGuess(100),
        ).guess,
        100,
      );
    });
  });

  group('scoring bands', () {
    /// Guess [offset] away from the target and return the finished state.
    WavelengthState guessOff(int offset) {
      final base = _dealWithTarget(50);
      return _apply(_guessing(base), SubmitGuess(50 + offset));
    }

    test('a bullseye scores four', () {
      expect(guessOff(0).band, 4);
      expect(guessOff(WavelengthState.kBullseyeWithin).band, 4);
      expect(guessOff(-WavelengthState.kBullseyeWithin).band, 4);
    });

    test('close scores three', () {
      expect(guessOff(WavelengthState.kBullseyeWithin + 1).band, 3);
      expect(guessOff(WavelengthState.kCloseWithin).band, 3);
    });

    test('near scores two', () {
      expect(guessOff(WavelengthState.kCloseWithin + 1).band, 2);
      expect(guessOff(WavelengthState.kNearWithin).band, 2);
    });

    test('a miss scores nothing', () {
      expect(guessOff(WavelengthState.kNearWithin + 1).band, 0);
      expect(guessOff(40).band, 0);
    });

    test('distance is symmetric', () {
      expect(guessOff(10).distance, guessOff(-10).distance);
    });
  });

  group('cooperative scoring', () {
    test('no score before the guess', () {
      final s = _guessing(engine.createInitialState(_setup()));
      expect(engine.roundScores(s), isEmpty);
    });

    test('everyone scores the same, clue-giver included', () {
      final base = _dealWithTarget(50);
      final s = _apply(_guessing(base), const SubmitGuess(50));
      final scores = engine.roundScores(s);

      expect(scores.keys.toSet(), base.playerOrder.toSet());
      expect(scores.values.toSet(), {4});
      expect(
        scores.containsKey(base.clueGiverId),
        isTrue,
        reason: 'it is one team — the clue-giver is on it',
      );
    });

    test('a miss awards nobody anything', () {
      final base = _dealWithTarget(50);
      final s = _apply(_guessing(base), const SubmitGuess(99));
      expect(engine.roundScores(s), isEmpty);
    });
  });

  group('purity and serialisation', () {
    test('applyMove does not mutate what it was given', () {
      final s = engine.createInitialState(_setup());
      engine.applyMove(s, const ClueGiven());
      expect(s.phase, WavelengthPhase.clue);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <WavelengthMove>[
        const ClueGiven(),
        const SubmitGuess(37),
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

    test('a guesser view round-trips with the target still hidden', () {
      final s = engine.createInitialState(_setup(players: 4));
      final id = s.playerOrder.firstWhere((i) => i != s.clueGiverId);

      final back = engine.viewFromJson(
        engine.viewToJson(engine.viewFor(s, id)),
      );

      expect(back.target, isNull);
      expect(back.youAreClueGiver, isFalse);
      expect(back.leftPole, s.leftPole);
    });
  });
}
