import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/snakes/snakes_engine.dart';
import 'package:no_signal/games/snakes/snakes_state.dart';

const engine = SnakesEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 3, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

SnakesState _apply(SnakesState state, SnakesMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(SnakesState state, SnakesMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

SnakesState _at(SnakesState state, PlayerId id, int square) =>
    state.copyWith(positions: {...state.positions, id: square});

/// A roll count whose next throw is [want].
int _rollCountFor(int seed, int want) {
  for (var n = 0; n < 5000; n++) {
    if (SnakesEngine.diceFor(seed, n) == want) return n;
  }
  fail('no throw of $want found for seed $seed');
}

/// Set the board up so the next throw is [dice] for whoever is on turn.
SnakesState _next(SnakesState state, int dice) =>
    state.copyWith(rollCount: _rollCountFor(state.seed, dice));

void main() {
  group('the board', () {
    test('has nine ladders and ten snakes', () {
      expect(kLadders, hasLength(9));
      expect(kSnakes, hasLength(10));
    });

    test('ladders go up and snakes go down', () {
      kLadders.forEach((from, to) => expect(to, greaterThan(from)));
      kSnakes.forEach((from, to) => expect(to, lessThan(from)));
    });

    test('no square is both a snake and a ladder', () {
      for (final head in kSnakes.keys) {
        expect(kLadders.containsKey(head), isFalse, reason: 'square $head');
      }
    });

    test('nothing starts or ends off the board', () {
      for (final entry in {...kLadders, ...kSnakes}.entries) {
        expect(entry.key, inInclusiveRange(1, kLastSquare));
        expect(entry.value, inInclusiveRange(1, kLastSquare));
      }
    });

    test('no ladder lands on a snake head, and no snake on a ladder foot', () {
      // A chain would be a surprise the printed board does not have: you would
      // climb a ladder and slide straight back down.
      for (final landing in kLadders.values) {
        expect(
          kSnakes.containsKey(landing),
          isFalse,
          reason: 'ladder to $landing',
        );
      }
      for (final landing in kSnakes.values) {
        expect(
          kLadders.containsKey(landing),
          isFalse,
          reason: 'snake down to $landing',
        );
      }
    });

    test('only one ladder reaches the hundred', () {
      expect(kLadders[80], kLastSquare);
      expect(kLadders.values.where((v) => v == kLastSquare), hasLength(1));
    });
  });

  group('setting off', () {
    late SnakesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('everybody starts off the board', () {
      for (final id in base.playerOrder) {
        expect(base.positionOf(id), kOffBoard);
      }
    });

    test('the first throw puts you on, no six needed', () {
      final state = _apply(_next(base, 3), const Throw('p0'));
      expect(state.positionOf('p0'), 3);
    });

    test('a one goes straight up the first ladder', () {
      // Square 1 is the foot of the 1→38 ladder, so the very first throw can
      // be worth thirty-eight.
      final state = _apply(_next(base, 1), const Throw('p0'));
      expect(state.positionOf('p0'), 38);
      expect(state.lastSlide, SlideKind.ladder);
    });

    test('refuses a table that is too small or too large', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 7)),
        throwsArgumentError,
      );
    });
  });

  group('snakes and ladders', () {
    late SnakesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('landing on a ladder foot climbs it', () {
      final state = _apply(_next(_at(base, 'p0', 25), 3), const Throw('p0'));
      expect(state.positionOf('p0'), 84, reason: '28 is the big one');
      expect(state.lastSlide, SlideKind.ladder);
      expect(state.lastFrom, 25);
      expect(state.lastTo, 84);
    });

    test('landing on a snake head slides down', () {
      final state = _apply(_next(_at(base, 'p0', 95), 3), const Throw('p0'));
      // 98 three from home, back to 78. The cruellest square on the board.
      expect(state.positionOf('p0'), 78);
      expect(state.lastSlide, SlideKind.snake);
    });

    test('an ordinary square does nothing', () {
      final state = _apply(_next(_at(base, 'p0', 40), 3), const Throw('p0'));
      expect(state.positionOf('p0'), 43);
      expect(state.lastSlide, SlideKind.none);
    });

    test('two players may share a square', () {
      var state = _at(base, 'p1', 43);
      state = _apply(_next(_at(state, 'p0', 40), 3), const Throw('p0'));
      expect(state.positionOf('p0'), 43);
      expect(state.positionOf('p1'), 43, reason: 'nobody gets knocked off');
    });
  });

  group('the finish', () {
    late SnakesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('landing exactly on a hundred wins', () {
      final state = _apply(_next(_at(base, 'p0', 97), 3), const Throw('p0'));
      expect(state.positionOf('p0'), kLastSquare);
      expect(state.winnerId, 'p0');
      expect(engine.isComplete(state), isTrue);
    });

    test('overshooting leaves you where you were', () {
      final state = _apply(_next(_at(base, 'p0', 97), 5), const Throw('p0'));
      expect(state.positionOf('p0'), 97);
      expect(state.lastSlide, SlideKind.blocked);
      expect(state.winnerId, isNull);
      expect(state.currentPlayer, 'p1', reason: 'the turn still passes');
    });

    test('the ladder at eighty wins it outright', () {
      final state = _apply(_next(_at(base, 'p0', 77), 3), const Throw('p0'));
      expect(state.positionOf('p0'), kLastSquare);
      expect(state.winnerId, 'p0');
    });
  });

  group('turns', () {
    late SnakesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('a plain throw passes the turn', () {
      final state = _apply(_next(base, 3), const Throw('p0'));
      expect(state.currentPlayer, 'p1');
    });

    test('a six throws again', () {
      final state = _apply(_next(_at(base, 'p0', 40), 6), const Throw('p0'));
      expect(state.currentPlayer, 'p0');
      expect(state.consecutiveSixes, 1);
    });

    test('three sixes and the turn is gone, and you do not move', () {
      final before = _at(base, 'p0', 40).copyWith(consecutiveSixes: 2);
      final state = _apply(_next(before, 6), const Throw('p0'));

      expect(state.positionOf('p0'), 40, reason: 'the third six is forfeit');
      expect(state.currentPlayer, 'p1');
      expect(state.consecutiveSixes, 0);
      expect(state.lastSlide, SlideKind.blocked);
    });

    test('a ladder does not buy another throw', () {
      // Otherwise 80 → 100 would be a win plus a free throw.
      final state = _apply(_next(_at(base, 'p0', 25), 3), const Throw('p0'));
      expect(state.positionOf('p0'), 84);
      expect(state.currentPlayer, 'p1');
    });
  });

  group('the dice', () {
    test('is decided by the seed and the throw count', () {
      for (var n = 0; n < 40; n++) {
        expect(SnakesEngine.diceFor(9, n), SnakesEngine.diceFor(9, n));
      }
    });

    test('is always one to six and uses all of them', () {
      final seen = <int>{};
      for (var n = 0; n < 300; n++) {
        final d = SnakesEngine.diceFor(4, n);
        expect(d, inInclusiveRange(1, 6));
        seen.add(d);
      }
      expect(seen, {1, 2, 3, 4, 5, 6});
    });

    test('a throw carries no number for anybody to forge', () {
      final json = engine.moveToJson(const Throw('p0'));
      expect(json.keys.toSet(), {'type', 'playerId'});
    });
  });

  group('scoring', () {
    late SnakesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('the winner collects for how far behind everybody was', () {
      var state = _at(base, 'p1', 30);
      state = _at(state, 'p2', 90);
      state = _apply(_next(_at(state, 'p0', 97), 3), const Throw('p0'));

      // 70 behind and 10 behind, a point per ten squares.
      final scores = engine.roundScores(state);
      expect(scores['p0'], 7 + 1);
      expect(scores['p1'], 0);
      expect(scores['p2'], 0);
    });

    test('an unfinished game scores nobody anything', () {
      expect(engine.roundScores(base).values.every((v) => v == 0), isTrue);
    });
  });

  group('illegal moves are refused, not thrown', () {
    late SnakesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('throwing out of turn', () {
      expect(_rejection(base, const Throw('p2')), contains('Not your turn'));
    });

    test('throwing once somebody has won', () {
      final won = _apply(_next(_at(base, 'p0', 97), 3), const Throw('p0'));
      expect(_rejection(won, const Throw('p1')), contains('round is over'));
    });

    test('a rejected throw does not advance the dice', () {
      engine.applyMove(base, const Throw('p1'));
      expect(base.rollCount, 0);
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'shakeTheBoard'}),
        throwsArgumentError,
      );
    });
  });

  group('rule #3 and #4', () {
    late SnakesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('the whole board is public — there is nothing to hide', () {
      final view = engine.viewFor(base, 'p2');
      for (final id in base.playerOrder) {
        expect(view.positions[id], base.positionOf(id));
      }
    });

    test('the seed and the throw count stay off the wire', () {
      final json = engine.viewToJson(engine.viewFor(base, 'p1'));
      expect(json.containsKey('seed'), isFalse);
      expect(json.containsKey('rollCount'), isFalse);
      expect(json.toString().contains('${base.seed}'), isFalse);
    });

    test('the throw belongs to whoever is named in it', () {
      expect(
        engine.authorityOf(base, const Throw('p1')),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
    });

    test('a view survives a round trip', () {
      final state = _apply(_next(_at(base, 'p0', 25), 3), const Throw('p0'));
      final view = engine.viewFor(state, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.positions, view.positions);
      expect(back.lastRoll, view.lastRoll);
      expect(back.lastFrom, view.lastFrom);
      expect(back.lastTo, view.lastTo);
      expect(back.lastSlide, SlideKind.ladder);
      expect(back.currentPlayer, view.currentPlayer);
    });
  });

  group('a whole game plays out', () {
    test('three players throw until somebody gets home', () {
      var state = engine.createInitialState(_setup(seed: 6));
      var throws = 0;

      while (!state.isFinished && throws < 5000) {
        throws++;
        state = _apply(state, Throw(state.currentPlayer));

        for (final id in state.playerOrder) {
          expect(state.positionOf(id), inInclusiveRange(0, kLastSquare));
        }
      }

      expect(state.isFinished, isTrue, reason: 'nobody home after $throws');
      expect(state.positionOf(state.winnerId!), kLastSquare);
    });

    test('the same seed replays the same game', () {
      SnakesState play(int seed) {
        var s = engine.createInitialState(_setup(seed: seed));
        var n = 0;
        while (!s.isFinished && n++ < 5000) {
          s = _apply(s, Throw(s.currentPlayer));
        }
        return s;
      }

      expect(play(31).positions, play(31).positions);
      expect(play(31).winnerId, play(31).winnerId);
    });
  });
}
