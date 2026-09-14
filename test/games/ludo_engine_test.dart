import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/ludo/ludo_engine.dart';
import 'package:no_signal/games/ludo/ludo_state.dart';

const engine = LudoEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

LudoState _apply(LudoState state, LudoMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(LudoState state, LudoMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// Put the board exactly where the test needs it.
///
/// Ludo is all about the positions, and hunting for a seed that produces
/// "a red token one square behind a green one" tests the search, not the rule.
LudoState _withTokens(LudoState state, PlayerId id, List<int> positions) =>
    state.copyWith(tokens: {...state.tokens, id: positions});

/// Force a roll to be waiting, so a move can be tested on its own.
LudoState _pending(LudoState state, int dice) =>
    state.copyWith(pendingRoll: dice);

/// A roll count whose next dice is [want], for tests that need a real roll.
int _rollCountFor(int seed, int want) {
  for (var n = 0; n < 5000; n++) {
    if (LudoEngine.diceFor(seed, n) == want) return n;
  }
  fail('no roll of $want found for seed $seed');
}

void main() {
  group('the board at the start', () {
    test('everybody has four tokens in the yard', () {
      final state = engine.createInitialState(_setup());
      for (final id in state.playerOrder) {
        expect(state.tokensOf(id), [kInYard, kInYard, kInYard, kInYard]);
      }
    });

    test('the four seats get the four colours, in board order', () {
      final state = engine.createInitialState(_setup());
      expect(state.colourOf('p0'), LudoColour.red);
      expect(state.colourOf('p1'), LudoColour.green);
      expect(state.colourOf('p2'), LudoColour.yellow);
      expect(state.colourOf('p3'), LudoColour.blue);
      // Thirteen apart, so nobody starts breathing down anybody's neck.
      expect(LudoColour.red.entryCell, 0);
      expect(LudoColour.green.entryCell, 13);
      expect(LudoColour.yellow.entryCell, 26);
      expect(LudoColour.blue.entryCell, 39);
    });

    test('two players get opposite sides', () {
      final state = engine.createInitialState(_setup(players: 2));
      expect(state.colourOf('p0'), LudoColour.red);
      expect(state.colourOf('p1'), LudoColour.green);
    });

    test('refuses a table that is too small or too large', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 5)),
        throwsArgumentError,
      );
    });
  });

  group('the dice', () {
    test('is decided by the seed and the roll count, not by the caller', () {
      // The whole anti-cheat argument in one assertion: the move carries no
      // number, so the same seed and count always give the same face.
      for (var n = 0; n < 50; n++) {
        expect(LudoEngine.diceFor(7, n), LudoEngine.diceFor(7, n));
      }
    });

    test('is always between one and six', () {
      for (var seed = 0; seed < 40; seed++) {
        for (var n = 0; n < 40; n++) {
          final d = LudoEngine.diceFor(seed, n);
          expect(d, greaterThanOrEqualTo(1));
          expect(d, lessThanOrEqualTo(6));
        }
      }
    });

    test('does not get stuck on one face', () {
      final seen = <int>{};
      for (var n = 0; n < 200; n++) {
        seen.add(LudoEngine.diceFor(3, n));
      }
      expect(seen, {1, 2, 3, 4, 5, 6});
    });

    test('lands roughly evenly over a long run', () {
      final counts = <int, int>{};
      for (var n = 0; n < 6000; n++) {
        final d = LudoEngine.diceFor(11, n);
        counts[d] = (counts[d] ?? 0) + 1;
      }
      // A thousand each, give or take. Loose bounds — this is checking the
      // dice is not visibly bent, not doing statistics.
      for (final face in [1, 2, 3, 4, 5, 6]) {
        expect(counts[face], greaterThan(800), reason: 'face $face is rare');
        expect(counts[face], lessThan(1200), reason: 'face $face is common');
      }
    });

    test('rolling advances the counter', () {
      final state = engine.createInitialState(_setup());
      final after = _apply(state, const RollDice('p0'));
      expect(after.rollCount, 1);
    });

    test('the same seed replays the same round', () {
      /// Play [turns] half-moves of identical bot Ludo from a given seed.
      LudoState play(int seed, int turns) {
        var s = engine.createInitialState(_setup(seed: seed));
        for (var i = 0; i < turns && !s.isFinished; i++) {
          final me = s.currentPlayer;
          if (s.pendingRoll == null) {
            s = _apply(s, RollDice(me));
            continue;
          }
          final legal = s.legalMoves(me, s.pendingRoll!);
          s = _apply(s, MoveToken(playerId: me, tokenIndex: legal.first));
        }
        return s;
      }

      final a = play(5, 60);
      final b = play(5, 60);

      expect(a.tokens, b.tokens);
      expect(a.currentPlayer, b.currentPlayer);
      expect(a.rollCount, b.rollCount);
      // And it actually got somewhere, so the comparison means something.
      expect(a.rollCount, greaterThan(10));

      // A different seed goes somewhere else.
      expect(play(6, 60).tokens, isNot(a.tokens));
    });
  });

  group('coming out of the yard', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('only a six opens the gate', () {
      expect(base.legalMoves('p0', 6), [0, 1, 2, 3]);
      for (final d in [1, 2, 3, 4, 5]) {
        expect(base.legalMoves('p0', d), isEmpty, reason: 'roll of $d');
      }
    });

    test('a token that comes out stands on its own entry cell', () {
      final state = _apply(
        _pending(base, 6),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.tokensOf('p0')[0], 0);
      expect(state.ringCellFor('p0', 0), 0);
    });

    test('a roll that cannot do anything passes the turn', () {
      // Everybody is in the yard; anything but a six is wasted.
      final seed = 42;
      final n = _rollCountFor(seed, 3);
      final ready = base.copyWith(rollCount: n);

      final after = _apply(ready, const RollDice('p0'));
      expect(after.pendingRoll, isNull);
      expect(after.currentPlayer, 'p1');
    });

    test('trying to move a yarded token without a six says why', () {
      final state = _pending(base, 4);
      expect(
        _rejection(state, const MoveToken(playerId: 'p0', tokenIndex: 0)),
        contains('needs a six'),
      );
    });
  });

  group('walking round the board', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('a token moves by exactly what was rolled', () {
      var state = _withTokens(base, 'p0', [10, kInYard, kInYard, kInYard]);
      state = _apply(
        _pending(state, 4),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.tokensOf('p0')[0], 14);
    });

    test('the ring wraps round for a colour that started late', () {
      final state = engine.createInitialState(_setup());
      // Blue enters at 39, so 20 steps along takes it past the top of the
      // ring and round to cell 7.
      expect(state.ringCellFor('p3', 20), 7);
    });

    test('a plain move hands the turn on', () {
      var state = _withTokens(base, 'p0', [10, kInYard, kInYard, kInYard]);
      state = _apply(
        _pending(state, 4),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.currentPlayer, 'p1');
    });

    test('a six lets you go again', () {
      var state = _withTokens(base, 'p0', [10, kInYard, kInYard, kInYard]);
      state = _apply(
        _pending(state, 6),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.currentPlayer, 'p0');
    });

    test('three sixes in a row and the turn is gone', () {
      var state = base.copyWith(consecutiveSixes: 2);
      final n = _rollCountFor(state.seed, 6);
      state = state.copyWith(rollCount: n);

      final after = _apply(state, const RollDice('p0'));
      expect(after.currentPlayer, 'p1');
      expect(after.pendingRoll, isNull);
      expect(after.consecutiveSixes, 0);
    });
  });

  group('captures', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('landing on somebody sends them back to the yard', () {
      // Green is 5 steps along, which is ring cell 18. Red needs to be on
      // ring cell 18 too: red enters at 0, so red progress 18.
      var state = _withTokens(base, 'p0', [14, kInYard, kInYard, kInYard]);
      state = _withTokens(state, 'p1', [5, kInYard, kInYard, kInYard]);
      expect(state.ringCellFor('p1', 5), 18);

      state = _apply(
        _pending(state, 4),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );

      expect(state.tokensOf('p0')[0], 18);
      expect(state.tokensOf('p1')[0], kInYard);
    });

    test('a capture buys another turn', () {
      var state = _withTokens(base, 'p0', [14, kInYard, kInYard, kInYard]);
      state = _withTokens(state, 'p1', [5, kInYard, kInYard, kInYard]);
      state = _apply(
        _pending(state, 4),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.currentPlayer, 'p0');
    });

    test('nobody can be knocked off a safe square', () {
      // Ring cell 21 is a star.
      var state = _withTokens(base, 'p0', [17, kInYard, kInYard, kInYard]);
      state = _withTokens(state, 'p1', [8, kInYard, kInYard, kInYard]);
      expect(state.ringCellFor('p1', 8), 21);
      expect(kSafeCells.contains(21), isTrue);

      state = _apply(
        _pending(state, 4),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );

      // Both are standing on the star, and green is untouched.
      expect(state.tokensOf('p0')[0], 21);
      expect(state.tokensOf('p1')[0], 8);
      // No capture, so no extra turn either.
      expect(state.currentPlayer, 'p1');
    });

    test('you cannot capture your own token', () {
      var state = _withTokens(base, 'p0', [14, 18, kInYard, kInYard]);
      state = _apply(
        _pending(state, 4),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.tokensOf('p0')[0], 18);
      expect(state.tokensOf('p0')[1], 18, reason: 'own token was sent home');
    });

    test('two tokens on one square both go back', () {
      var state = _withTokens(base, 'p0', [14, kInYard, kInYard, kInYard]);
      state = _withTokens(state, 'p1', [5, 5, kInYard, kInYard]);
      state = _apply(
        _pending(state, 4),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.tokensOf('p1'), [kInYard, kInYard, kInYard, kInYard]);
    });

    test('a token up the home column is out of reach', () {
      // Home progress has no ring cell, so nothing can land on it.
      var state = _withTokens(base, 'p1', [54, kInYard, kInYard, kInYard]);
      expect(state.ringCellFor('p1', 54), isNull);

      state = _withTokens(state, 'p0', [14, kInYard, kInYard, kInYard]);
      state = _apply(
        _pending(state, 4),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.tokensOf('p1')[0], 54);
    });
  });

  group('getting home', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('the finish needs an exact count', () {
      // One short of home: only a one will do.
      final state = _withTokens(base, 'p0', [
        kFinish - 1,
        kInYard,
        kInYard,
        kInYard,
      ]);
      expect(state.legalMoves('p0', 1), [0]);
      for (final d in [2, 3, 4, 5]) {
        expect(state.legalMoves('p0', d), isEmpty, reason: 'roll of $d');
      }
      // A six would overshoot too, but it can still bring another token out.
      expect(state.legalMoves('p0', 6), [1, 2, 3]);
    });

    test('overshooting is refused with a reason', () {
      final state = _pending(
        _withTokens(base, 'p0', [kFinish - 1, kFinish, kFinish, kFinish]),
        5,
      );
      expect(
        _rejection(state, const MoveToken(playerId: 'p0', tokenIndex: 0)),
        contains('cannot move 5'),
      );
    });

    test('getting a token home buys another turn', () {
      var state = _withTokens(base, 'p0', [
        kFinish - 3,
        kInYard,
        kInYard,
        kInYard,
      ]);
      state = _apply(
        _pending(state, 3),
        const MoveToken(playerId: 'p0', tokenIndex: 0),
      );
      expect(state.tokensOf('p0')[0], kFinish);
      expect(state.currentPlayer, 'p0');
    });

    test('a token that is home never moves again', () {
      final state = _withTokens(base, 'p0', [
        kFinish,
        kInYard,
        kInYard,
        kInYard,
      ]);
      expect(state.legalMoves('p0', 1), isEmpty);
      expect(state.legalMoves('p0', 6), [1, 2, 3]);
    });

    test('all four home wins the round', () {
      var state = _withTokens(base, 'p0', [
        kFinish,
        kFinish,
        kFinish,
        kFinish - 2,
      ]);
      state = _apply(
        _pending(state, 2),
        const MoveToken(playerId: 'p0', tokenIndex: 3),
      );

      expect(state.winnerId, 'p0');
      expect(engine.isComplete(state), isTrue);
    });
  });

  group('scoring', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('the winner scores for every enemy token still out', () {
      var state = _withTokens(base, 'p0', [
        kFinish,
        kFinish,
        kFinish,
        kFinish - 1,
      ]);
      // p1 got two home, p2 one, p3 none.
      state = _withTokens(state, 'p1', [kFinish, kFinish, 4, kInYard]);
      state = _withTokens(state, 'p2', [kFinish, 3, 2, kInYard]);
      state = _withTokens(state, 'p3', [kInYard, kInYard, kInYard, kInYard]);

      state = _apply(
        _pending(state, 1),
        const MoveToken(playerId: 'p0', tokenIndex: 3),
      );

      // 2 + 3 + 4 still out.
      final scores = engine.roundScores(state);
      expect(scores['p0'], 9);
      expect(scores['p1'], 0);
      expect(scores['p2'], 0);
      expect(scores['p3'], 0);
    });

    test('a crushing win is worth more than a close one', () {
      LudoState finish(List<List<int>> others) {
        var s = _withTokens(base, 'p0', [
          kFinish,
          kFinish,
          kFinish,
          kFinish - 1,
        ]);
        for (var i = 0; i < others.length; i++) {
          s = _withTokens(s, 'p${i + 1}', others[i]);
        }
        return _apply(
          _pending(s, 1),
          const MoveToken(playerId: 'p0', tokenIndex: 3),
        );
      }

      final crushing = finish([
        [kInYard, kInYard, kInYard, kInYard],
        [kInYard, kInYard, kInYard, kInYard],
        [kInYard, kInYard, kInYard, kInYard],
      ]);
      final close = finish([
        [kFinish, kFinish, kFinish, 5],
        [kFinish, kFinish, kFinish, 5],
        [kFinish, kFinish, kFinish, 5],
      ]);

      expect(engine.roundScores(crushing)['p0'], 12);
      expect(engine.roundScores(close)['p0'], 3);
    });

    test('an unfinished round scores nobody anything', () {
      expect(engine.roundScores(base).values.every((v) => v == 0), isTrue);
    });
  });

  group('illegal moves are refused, not thrown', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('rolling out of turn', () {
      expect(_rejection(base, const RollDice('p2')), contains('Not your turn'));
    });

    test('rolling twice', () {
      final state = _pending(base, 4);
      expect(
        _rejection(state, const RollDice('p0')),
        contains('already rolled'),
      );
    });

    test('moving before rolling', () {
      expect(
        _rejection(base, const MoveToken(playerId: 'p0', tokenIndex: 0)),
        contains('Roll the dice first'),
      );
    });

    test('moving a token that does not exist', () {
      final state = _pending(base, 6);
      expect(
        _rejection(state, const MoveToken(playerId: 'p0', tokenIndex: 9)),
        contains('no token 9'),
      );
    });

    test('anything at all once somebody has won', () {
      var state = _withTokens(base, 'p0', [
        kFinish,
        kFinish,
        kFinish,
        kFinish - 1,
      ]);
      state = _apply(
        _pending(state, 1),
        const MoveToken(playerId: 'p0', tokenIndex: 3),
      );
      expect(
        _rejection(state, const RollDice('p1')),
        contains('round is over'),
      );
    });

    test('a rejected move changes nothing', () {
      engine.applyMove(base, const RollDice('p3'));
      expect(base.rollCount, 0);
      expect(base.currentPlayer, 'p0');
    });
  });

  group('rule #4 — who may send what', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('both moves belong to the person named in them', () {
      expect(
        engine.authorityOf(base, const RollDice('p2')),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p2'),
      );
      expect(
        engine.authorityOf(
          base,
          const MoveToken(playerId: 'p1', tokenIndex: 0),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
    });

    test('a roll carries no number for anybody to forge', () {
      final json = engine.moveToJson(const RollDice('p0'));
      expect(json.containsKey('dice'), isFalse);
      expect(json.keys.toSet(), {'type', 'playerId'});
    });
  });

  group('rule #3 — the view', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('the whole board is public, because a Ludo board is face up', () {
      final view = engine.viewFor(base, 'p2');
      for (final id in base.playerOrder) {
        expect(view.tokens[id], base.tokensOf(id));
      }
    });

    test('the roll and the legal moves belong to whoever is on turn', () {
      final state = _pending(
        _withTokens(base, 'p0', [10, kInYard, kInYard, kInYard]),
        4,
      );

      expect(engine.viewFor(state, 'p0').pendingRoll, 4);
      expect(engine.viewFor(state, 'p0').yourLegalMoves, [0]);

      // Not p1's roll to use, so not in p1's view.
      expect(engine.viewFor(state, 'p1').pendingRoll, isNull);
      expect(engine.viewFor(state, 'p1').yourLegalMoves, isEmpty);
      expect(engine.viewFor(state, 'p1').yourTurn, isFalse);
    });

    test('each player is told their own colour', () {
      expect(engine.viewFor(base, 'p0').yourColour, LudoColour.red);
      expect(engine.viewFor(base, 'p3').yourColour, LudoColour.blue);
    });

    test('the seed and the roll count never leave the host', () {
      // These two are the dice. Send them and anybody can compute every roll
      // for the rest of the round before it happens.
      final json = engine.viewToJson(engine.viewFor(base, 'p1'));
      expect(json.containsKey('seed'), isFalse);
      expect(json.containsKey('rollCount'), isFalse);
      expect(json.toString().contains('${base.seed}'), isFalse);
    });
  });

  group('the wire format', () {
    late LudoState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('every move survives a round trip', () {
      final moves = <LudoMove>[
        const RollDice('p0'),
        const MoveToken(playerId: 'p3', tokenIndex: 2),
      ];
      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'nudgeTheBoard'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip', () {
      final state = _pending(
        _withTokens(base, 'p0', [10, 54, kFinish, kInYard]),
        4,
      );
      final view = engine.viewFor(state, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.tokens, view.tokens);
      expect(back.colours, view.colours);
      expect(back.currentPlayer, view.currentPlayer);
      expect(back.yourColour, view.yourColour);
      expect(back.pendingRoll, view.pendingRoll);
      expect(back.yourLegalMoves, view.yourLegalMoves);
      expect(back.homeCounts, view.homeCounts);
    });
  });

  group('a whole game plays out', () {
    test('four bots roll and move until somebody wins, legally throughout', () {
      var state = engine.createInitialState(_setup(seed: 8));
      var turns = 0;

      while (!state.isFinished && turns < 20000) {
        turns++;
        final me = state.currentPlayer;

        if (state.pendingRoll == null) {
          state = _apply(state, RollDice(me));
          continue;
        }

        final legal = state.legalMoves(me, state.pendingRoll!);
        expect(
          legal,
          isNotEmpty,
          reason: 'a roll was left pending with nothing to do',
        );

        // Furthest token first — a bot, but a consistent one.
        legal.sort((a, b) => state.tokensOf(me)[b] - state.tokensOf(me)[a]);
        state = _apply(state, MoveToken(playerId: me, tokenIndex: legal.first));

        // Sixteen tokens, always, wherever they are.
        final total = state.playerOrder
            .map((id) => state.tokensOf(id).length)
            .fold(0, (a, b) => a + b);
        expect(total, 16, reason: 'tokens went missing on turn $turns');
      }

      expect(state.isFinished, isTrue, reason: 'no winner after $turns turns');
      expect(
        state.tokensOf(state.winnerId!).every((t) => t == kFinish),
        isTrue,
      );
    });

    test('a two player game also finishes', () {
      var state = engine.createInitialState(_setup(players: 2, seed: 21));
      var turns = 0;

      while (!state.isFinished && turns < 20000) {
        turns++;
        final me = state.currentPlayer;
        if (state.pendingRoll == null) {
          state = _apply(state, RollDice(me));
          continue;
        }
        final legal = state.legalMoves(me, state.pendingRoll!);
        legal.sort((a, b) => state.tokensOf(me)[b] - state.tokensOf(me)[a]);
        state = _apply(state, MoveToken(playerId: me, tokenIndex: legal.first));
      }

      expect(state.isFinished, isTrue);
    });
  });
}
