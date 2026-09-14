import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/yahtzee/yahtzee_engine.dart';
import 'package:no_signal/games/yahtzee/yahtzee_state.dart';

const engine = YahtzeeEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 3, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

YahtzeeState _apply(YahtzeeState state, YahtzeeMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(YahtzeeState state, YahtzeeMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// Force a hand of dice directly, so a scoring rule can be tested without
/// hunting for a seed that happens to produce it.
YahtzeeState _withDice(YahtzeeState state, List<int> dice, {int rollsUsed = 1}) =>
    state.copyWith(dice: dice, rollsUsed: rollsUsed);

void main() {
  group('the start of a game', () {
    test('everybody starts with a blank scorecard', () {
      final state = engine.createInitialState(_setup());
      for (final id in state.playerOrder) {
        expect(state.scorecardOf(id).isComplete, isFalse);
        for (final c in YahtzeeCategory.values) {
          expect(state.scorecardOf(id).isFilled(c), isFalse);
        }
      }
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

    test('min and max players are 2 and 6', () {
      expect(engine.minPlayers, 2);
      expect(engine.maxPlayers, 6);
    });
  });

  group('the dice', () {
    test('is decided by seed, roll count and die index, not by the caller', () {
      for (var n = 0; n < 30; n++) {
        for (var d = 0; d < kDiceCount; d++) {
          expect(
            YahtzeeEngine.diceFor(7, n, d),
            YahtzeeEngine.diceFor(7, n, d),
          );
        }
      }
    });

    test('is always between one and six', () {
      for (var seed = 0; seed < 20; seed++) {
        for (var n = 0; n < 20; n++) {
          for (var d = 0; d < kDiceCount; d++) {
            final v = YahtzeeEngine.diceFor(seed, n, d);
            expect(v, greaterThanOrEqualTo(1));
            expect(v, lessThanOrEqualTo(6));
          }
        }
      }
    });

    test('different die indices in the same roll can differ', () {
      final seen = <int>{};
      for (var d = 0; d < kDiceCount; d++) {
        seen.add(YahtzeeEngine.diceFor(3, 0, d));
      }
      // Not a strict guarantee for every seed, but true for this one — enough
      // to show the die index actually participates in the derivation.
      expect(seen.length, greaterThan(1));
    });

    test('rolling advances the counter and fills all five dice at first', () {
      final state = engine.createInitialState(_setup());
      final after = _apply(state, const YahtzeeRollDice('p0', {}));
      expect(after.rollCount, 1);
      expect(after.rollsUsed, 1);
      expect(after.dice.length, kDiceCount);
      expect(after.held, [false, false, false, false, false]);
    });

    test('held dice are kept exactly; the rest change identity of roll', () {
      var state = engine.createInitialState(_setup());
      state = _apply(state, const YahtzeeRollDice('p0', {}));
      final firstRoll = [...state.dice];

      // Hold die 0, re-roll the rest.
      state = _apply(state, YahtzeeRollDice('p0', {0}));
      expect(state.dice[0], firstRoll[0]);
      expect(state.held, [true, false, false, false, false]);
      expect(state.rollsUsed, 2);
    });
  });

  group('illegal moves are refused, not thrown', () {
    late YahtzeeState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('rolling out of turn', () {
      expect(
        _rejection(base, const YahtzeeRollDice('p1', {})),
        contains('Not your turn'),
      );
    });

    test('rolling a fourth time', () {
      var state = base;
      for (var i = 0; i < 3; i++) {
        state = _apply(state, const YahtzeeRollDice('p0', {}));
      }
      expect(
        _rejection(state, const YahtzeeRollDice('p0', {})),
        contains('already rolled three times'),
      );
    });

    test('choosing a category before rolling at least once', () {
      expect(
        _rejection(base, const YahtzeeChooseCategory('p0', YahtzeeCategory.chance)),
        contains('Roll the dice first'),
      );
    });

    test('choosing a category that is already filled', () {
      var state = _apply(base, const YahtzeeRollDice('p0', {}));
      state = _apply(
        state,
        const YahtzeeChooseCategory('p0', YahtzeeCategory.chance),
      );
      expect(state.scorecardOf('p0').isFilled(YahtzeeCategory.chance), isTrue);

      // Bots fill every other open category for p1 and p2, one roll each,
      // until it comes back round to p0.
      while (state.currentPlayer != 'p0') {
        final me = state.currentPlayer;
        state = _apply(state, YahtzeeRollDice(me, {}));
        state = _apply(state, YahtzeeChooseCategory(me, _firstOpen(state, me)));
      }

      state = _apply(state, const YahtzeeRollDice('p0', {}));
      expect(
        _rejection(
          state,
          const YahtzeeChooseCategory('p0', YahtzeeCategory.chance),
        ),
        contains('already filled'),
      );
    });

    test('choosing an invalid held die index is refused', () {
      expect(
        _rejection(base, const YahtzeeRollDice('p0', {9})),
        contains('no die 9'),
      );
    });

    test('a rejected move changes nothing', () {
      engine.applyMove(base, const YahtzeeRollDice('p2', {}));
      expect(base.rollCount, 0);
      expect(base.currentPlayer, 'p0');
    });

    test('anything at all once the game is over', () {
      final finished = _finishedGame();
      expect(
        _rejection(finished, const YahtzeeRollDice('p0', {})),
        contains('game is over'),
      );
    });
  });

  group('upper section scoring', () {
    test('ones through sixes count only the matching faces', () {
      expect(YahtzeeState.scoreFor(YahtzeeCategory.ones, [1, 1, 3, 4, 5]), 2);
      expect(YahtzeeState.scoreFor(YahtzeeCategory.sixes, [6, 6, 6, 2, 1]), 18);
      expect(YahtzeeState.scoreFor(YahtzeeCategory.fours, [1, 2, 3, 5, 6]), 0);
    });
  });

  group('n of a kind', () {
    test('three of a kind sums all five dice, not just the triple', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.threeOfAKind, [3, 3, 3, 5, 6]),
        20,
      );
    });

    test('three of a kind fails without a triple', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.threeOfAKind, [3, 3, 4, 5, 6]),
        0,
      );
    });

    test('four of a kind sums all five dice', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.fourOfAKind, [2, 2, 2, 2, 6]),
        14,
      );
    });

    test('a Yahtzee still satisfies four of a kind', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.fourOfAKind, [5, 5, 5, 5, 5]),
        25,
      );
    });
  });

  group('full house', () {
    test('a triple plus a pair scores 25', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.fullHouse, [2, 2, 5, 5, 5]),
        25,
      );
    });

    test('five of a kind also counts as a full house here', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.fullHouse, [4, 4, 4, 4, 4]),
        25,
      );
    });

    test('two pairs and a spare do not qualify', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.fullHouse, [2, 2, 5, 5, 6]),
        0,
      );
    });

    test('four of a kind alone does not qualify', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.fullHouse, [2, 2, 2, 2, 6]),
        0,
      );
    });
  });

  group('straights', () {
    test('a small straight is any four in a row, duplicates ignored', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.smallStraight, [1, 2, 3, 4, 4]),
        30,
      );
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.smallStraight, [2, 3, 4, 5, 6]),
        30,
      );
    });

    test('a small straight fails without four consecutive faces', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.smallStraight, [1, 2, 4, 5, 6]),
        0,
      );
    });

    test('a large straight needs all five in a row', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.largeStraight, [1, 2, 3, 4, 5]),
        40,
      );
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.largeStraight, [2, 3, 4, 5, 6]),
        40,
      );
    });

    test('a large straight fails on a four-in-a-row that is not exactly five', () {
      expect(
        YahtzeeState.scoreFor(YahtzeeCategory.largeStraight, [1, 2, 3, 4, 4]),
        0,
      );
    });
  });

  group('Yahtzee and chance', () {
    test('five of a kind scores 50', () {
      expect(YahtzeeState.scoreFor(YahtzeeCategory.yahtzee, [6, 6, 6, 6, 6]), 50);
    });

    test('anything short of five matching scores zero', () {
      expect(YahtzeeState.scoreFor(YahtzeeCategory.yahtzee, [6, 6, 6, 6, 5]), 0);
    });

    test('chance is always just the total', () {
      expect(YahtzeeState.scoreFor(YahtzeeCategory.chance, [1, 2, 3, 4, 5]), 15);
    });
  });

  group('choosing a category via the engine', () {
    test('scores the current dice into the chosen box', () {
      var state = engine.createInitialState(_setup());
      state = _withDice(state, [4, 4, 4, 2, 2]);
      state = _apply(
        state,
        const YahtzeeChooseCategory('p0', YahtzeeCategory.fullHouse),
      );
      expect(state.scorecardOf('p0').scoreOf(YahtzeeCategory.fullHouse), 25);
    });

    test('a deliberate zero is a legitimate, filled score', () {
      var state = engine.createInitialState(_setup());
      state = _withDice(state, [1, 2, 3, 4, 6]); // no straight, no pair
      state = _apply(
        state,
        const YahtzeeChooseCategory('p0', YahtzeeCategory.largeStraight),
      );
      expect(state.scorecardOf('p0').isFilled(YahtzeeCategory.largeStraight), isTrue);
      expect(state.scorecardOf('p0').scoreOf(YahtzeeCategory.largeStraight), 0);
    });

    test('advances the turn and resets rolls-used for the next player', () {
      var state = engine.createInitialState(_setup());
      state = _apply(state, const YahtzeeRollDice('p0', {}));
      state = _apply(
        state,
        const YahtzeeChooseCategory('p0', YahtzeeCategory.chance),
      );
      expect(state.currentPlayer, 'p1');
      expect(state.rollsUsed, 0);
      expect(state.held, [false, false, false, false, false]);
    });
  });

  group('the upper-section bonus', () {
    test('63 or more on the upper six earns 35 extra points', () {
      var card = YahtzeeScorecard.empty();
      // Three of each face, upper section: 3+6+9+12+15+18 = 63.
      card = card.withScore(YahtzeeCategory.ones, 3);
      card = card.withScore(YahtzeeCategory.twos, 6);
      card = card.withScore(YahtzeeCategory.threes, 9);
      card = card.withScore(YahtzeeCategory.fours, 12);
      card = card.withScore(YahtzeeCategory.fives, 15);
      card = card.withScore(YahtzeeCategory.sixes, 18);

      expect(card.upperTotal, 63);
      expect(card.earnsUpperBonus, isTrue);
      expect(card.total, 63 + kUpperBonusPoints);
    });

    test('62 falls one short and earns nothing', () {
      var card = YahtzeeScorecard.empty();
      card = card.withScore(YahtzeeCategory.ones, 3);
      card = card.withScore(YahtzeeCategory.twos, 6);
      card = card.withScore(YahtzeeCategory.threes, 9);
      card = card.withScore(YahtzeeCategory.fours, 12);
      card = card.withScore(YahtzeeCategory.fives, 15);
      card = card.withScore(YahtzeeCategory.sixes, 17);

      expect(card.upperTotal, 62);
      expect(card.earnsUpperBonus, isFalse);
      expect(card.total, 62);
    });

    test('lower-section scores never count toward the bonus', () {
      var card = YahtzeeScorecard.empty();
      card = card.withScore(YahtzeeCategory.yahtzee, 50);
      card = card.withScore(YahtzeeCategory.chance, 30);
      expect(card.upperTotal, 0);
      expect(card.earnsUpperBonus, isFalse);
      expect(card.total, 80);
    });
  });

  group('the round ends when everybody has filled all thirteen boxes', () {
    test('is not finished with boxes still open', () {
      final state = engine.createInitialState(_setup());
      expect(state.isFinished, isFalse);
      expect(engine.isComplete(state), isFalse);
    });

    test('finishes once every scorecard is full, and scores match the totals', () {
      final state = _finishedGame();
      expect(state.isFinished, isTrue);
      expect(engine.isComplete(state), isTrue);

      final scores = engine.roundScores(state);
      for (final id in state.playerOrder) {
        expect(scores[id], state.scorecardOf(id).total);
      }
    });
  });

  group('rule #4 — who may send what', () {
    test('both moves belong to the person named in them', () {
      final base = engine.createInitialState(_setup());
      expect(
        engine.authorityOf(base, const YahtzeeRollDice('p2', {})),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p2'),
      );
      expect(
        engine.authorityOf(
          base,
          const YahtzeeChooseCategory('p1', YahtzeeCategory.chance),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
    });

    test('a roll carries no dice faces for anybody to forge', () {
      final json = engine.moveToJson(const YahtzeeRollDice('p0', {1, 2}));
      expect(json.containsKey('dice'), isFalse);
      expect(json.keys.toSet(), {'type', 'playerId', 'held'});
    });
  });

  group('rule #3 — the view', () {
    test('every scorecard is public, because Yahtzee is played face up', () {
      final base = engine.createInitialState(_setup());
      final view = engine.viewFor(base, 'p2');
      for (final id in base.playerOrder) {
        expect(view.scorecards[id]!.entries, base.scorecardOf(id).entries);
      }
    });

    test('the seed and the roll count never leave the host', () {
      final base = engine.createInitialState(_setup());
      final json = engine.viewToJson(engine.viewFor(base, 'p1'));
      expect(json.containsKey('seed'), isFalse);
      expect(json.containsKey('rollCount'), isFalse);
      expect(json.toString().contains('${base.seed}'), isFalse);
    });
  });

  group('the wire format', () {
    test('every move survives a round trip', () {
      final moves = <YahtzeeMove>[
        const YahtzeeRollDice('p0', {}),
        const YahtzeeRollDice('p1', {0, 2, 4}),
        const YahtzeeChooseCategory('p2', YahtzeeCategory.largeStraight),
      ];
      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'shakeTheCup'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip', () {
      var state = engine.createInitialState(_setup());
      state = _apply(state, const YahtzeeRollDice('p0', {}));
      final view = engine.viewFor(state, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.dice, view.dice);
      expect(back.held, view.held);
      expect(back.rollsUsed, view.rollsUsed);
      expect(back.currentPlayer, view.currentPlayer);
      expect(back.isFinished, view.isFinished);
      for (final id in view.playerOrder) {
        expect(back.scorecards[id]!.entries, view.scorecards[id]!.entries);
      }
    });
  });

  group('a whole game plays out', () {
    test('bots fill every box for every player and the game ends', () {
      final state = _finishedGame();
      for (final id in state.playerOrder) {
        expect(state.scorecardOf(id).isComplete, isTrue);
      }
    });
  });
}

YahtzeeCategory _firstOpen(YahtzeeState state, PlayerId id) => YahtzeeCategory
    .values
    .firstWhere((c) => !state.scorecardOf(id).isFilled(c));

/// Play a whole legal game to completion with simple bots: roll three times,
/// then fill the first open category. Used by tests that need a finished
/// game rather than one specific position.
YahtzeeState _finishedGame({int players = 3, int seed = 99}) {
  var state = YahtzeeEngine().createInitialState(_setup(players: players, seed: seed));
  var guard = 0;
  while (!state.isFinished) {
    guard++;
    if (guard > 100000) {
      fail('game did not finish — turn/roll logic likely stuck');
    }
    final me = state.currentPlayer;
    if (state.rollsUsed < kMaxRolls) {
      state = _apply(state, YahtzeeRollDice(me, {}));
      continue;
    }
    state = _apply(state, YahtzeeChooseCategory(me, _firstOpen(state, me)));
  }
  return state;
}
