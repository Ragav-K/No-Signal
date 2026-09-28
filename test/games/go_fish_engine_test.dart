import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/go_fish/go_fish_engine.dart';
import 'package:no_signal/games/go_fish/go_fish_state.dart';

const engine = GoFishEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

GoFishState _apply(GoFishState state, AskForRank move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(GoFishState state, AskForRank move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// Rebuild a state with hands of our choosing, so tests can say what they
/// mean instead of searching a thousand seeds for a lucky deal.
GoFishState _withHands(
  GoFishState state,
  Map<PlayerId, List<GoFishCard>> hands,
) => state.copyWith(hands: {...state.hands, ...hands});

void main() {
  group('the deal', () {
    test('7 cards each for 2-4 players', () {
      for (final n in [2, 3, 4]) {
        final state = engine.createInitialState(_setup(players: n));
        for (final id in state.playerOrder) {
          expect(state.handOf(id).length, 7);
        }
      }
    });

    test('5 cards each for 5-6 players', () {
      for (final n in [5, 6]) {
        final state = engine.createInitialState(_setup(players: n));
        for (final id in state.playerOrder) {
          expect(state.handOf(id).length, 5);
        }
      }
    });

    test('all 52 cards are accounted for', () {
      final state = engine.createInitialState(_setup());
      // Books remove cards from hands, so the raw total is hand + pile cards
      // plus 4 per laid-down book.
      final cardTotal =
          state.drawPile.length +
          state.hands.values.fold(0, (s, h) => s + h.length) +
          state.books.values.fold(0, (s, b) => s + b.length) * 4;
      expect(cardTotal, 52);
    });

    test('the same seed deals the same hands', () {
      final a = engine.createInitialState(_setup(seed: 99));
      final b = engine.createInitialState(_setup(seed: 99));
      expect(a.handOf('p0'), b.handOf('p0'));
      expect(a.drawPile, b.drawPile);
    });

    test('different seeds deal differently', () {
      final a = engine.createInitialState(_setup(seed: 1));
      final b = engine.createInitialState(_setup(seed: 2));
      expect(a.handOf('p0'), isNot(b.handOf('p0')));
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

  group('illegal moves are refused, not thrown', () {
    late GoFishState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('asking out of turn', () {
      expect(
        _rejection(
          base,
          AskForRank(
            playerId: 'p1',
            targetPlayerId: 'p2',
            rank: GoFishRank.ace,
          ),
        ),
        contains('Not your turn'),
      );
    });

    test('asking yourself', () {
      final state = _withHands(base, {
        'p0': [const GoFishCard(GoFishSuit.clubs, GoFishRank.ace)],
      });
      expect(
        _rejection(
          state,
          AskForRank(
            playerId: 'p0',
            targetPlayerId: 'p0',
            rank: GoFishRank.ace,
          ),
        ),
        contains('cannot ask yourself'),
      );
    });

    test('asking for a rank you do not hold', () {
      final state = _withHands(base, {
        'p0': [const GoFishCard(GoFishSuit.clubs, GoFishRank.r2)],
      });
      expect(
        _rejection(
          state,
          AskForRank(
            playerId: 'p0',
            targetPlayerId: 'p1',
            rank: GoFishRank.king,
          ),
        ),
        contains('must hold at least one'),
      );
    });

    test('a rejected move changes nothing at all', () {
      final before = base;
      engine.applyMove(
        before,
        AskForRank(playerId: 'p2', targetPlayerId: 'p1', rank: GoFishRank.ace),
      );
      expect(before.currentPlayer, 'p0');
      expect(before.handOf('p0').length, base.handOf('p0').length);
    });
  });

  group('a successful ask', () {
    late GoFishState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('transfers every matching card and grants another turn', () {
      final state = _withHands(base, {
        'p0': [
          const GoFishCard(GoFishSuit.clubs, GoFishRank.ace),
          const GoFishCard(GoFishSuit.hearts, GoFishRank.r2),
        ],
        'p1': [
          const GoFishCard(GoFishSuit.diamonds, GoFishRank.ace),
          const GoFishCard(GoFishSuit.spades, GoFishRank.ace),
          const GoFishCard(GoFishSuit.clubs, GoFishRank.r3),
        ],
      });

      final result = _apply(
        state,
        AskForRank(playerId: 'p0', targetPlayerId: 'p1', rank: GoFishRank.ace),
      );

      // p0 now holds all three aces (their own plus the two taken).
      final aces = result
          .handOf('p0')
          .where((c) => c.rank == GoFishRank.ace)
          .length;
      expect(aces, 3);
      expect(
        result.handOf('p1').where((c) => c.rank == GoFishRank.ace),
        isEmpty,
      );
      // The turn stayed with the asker.
      expect(result.currentPlayer, 'p0');
      expect(result.lastResult?.hit, isTrue);
      expect(result.lastResult?.cardsTransferred, 2);
    });
  });

  group('a failed ask — go fish', () {
    late GoFishState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('draws from the pile and passes the turn', () {
      // Rig a draw pile whose top card is not the asked rank, so the "go
      // again on a caught fish" branch does not fire and we get the plain
      // pass-the-turn behaviour to assert on.
      var state = _withHands(base, {
        'p0': [const GoFishCard(GoFishSuit.clubs, GoFishRank.ace)],
        'p1': [const GoFishCard(GoFishSuit.hearts, GoFishRank.r2)],
      });
      state = state.copyWith(
        drawPile: [
          ...state.drawPile.where((c) => c.rank != GoFishRank.ace),
          const GoFishCard(GoFishSuit.spades, GoFishRank.r5),
        ],
      );
      final pileBefore = state.drawPile.length;
      final handBefore = state.handOf('p0').length;

      final result = _apply(
        state,
        AskForRank(playerId: 'p0', targetPlayerId: 'p1', rank: GoFishRank.ace),
      );

      expect(result.handOf('p0').length, handBefore + 1);
      expect(result.drawPile.length, pileBefore - 1);
      expect(result.currentPlayer, 'p1');
      expect(result.lastResult?.hit, isFalse);
      expect(result.lastResult?.caughtOnFish, isFalse);
    });

    test('drawing exactly the asked rank grants another turn instead', () {
      var state = _withHands(base, {
        'p0': [const GoFishCard(GoFishSuit.clubs, GoFishRank.ace)],
        'p1': [const GoFishCard(GoFishSuit.hearts, GoFishRank.r2)],
      });
      state = state.copyWith(
        drawPile: [
          ...state.drawPile.where(
            (c) => !(c.rank == GoFishRank.ace && c.suit == GoFishSuit.diamonds),
          ),
          const GoFishCard(GoFishSuit.diamonds, GoFishRank.ace),
        ],
      );

      final result = _apply(
        state,
        AskForRank(playerId: 'p0', targetPlayerId: 'p1', rank: GoFishRank.ace),
      );

      expect(result.currentPlayer, 'p0');
      expect(result.lastResult?.caughtOnFish, isTrue);
    });
  });

  group('books', () {
    late GoFishState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('a completed set of four lays down as a book and scores a point', () {
      final state =
          _withHands(base, {
            'p0': [
              const GoFishCard(GoFishSuit.clubs, GoFishRank.king),
              const GoFishCard(GoFishSuit.hearts, GoFishRank.king),
              const GoFishCard(GoFishSuit.spades, GoFishRank.king),
            ],
            'p1': [const GoFishCard(GoFishSuit.diamonds, GoFishRank.king)],
          }).copyWith(
            drawPile: base.drawPile
                .where((card) => card.rank != GoFishRank.king)
                .toList(),
          );

      final result = _apply(
        state,
        AskForRank(playerId: 'p0', targetPlayerId: 'p1', rank: GoFishRank.king),
      );

      expect(result.booksOf('p0'), [GoFishRank.king]);
      expect(
        result.handOf('p0').where((c) => c.rank == GoFishRank.king),
        isEmpty,
      );
      expect(engine.roundScores(result)['p0'], 1);
    });

    test('an emptied hand refills so the player cannot deadlock', () {
      var state = engine.createInitialState(_setup(players: 2));
      state = state.copyWith(
        hands: {
          'p0': [
            const GoFishCard(GoFishSuit.clubs, GoFishRank.king),
            const GoFishCard(GoFishSuit.hearts, GoFishRank.king),
            const GoFishCard(GoFishSuit.spades, GoFishRank.king),
          ],
          'p1': [const GoFishCard(GoFishSuit.diamonds, GoFishRank.king)],
        },
        drawPile: const [
          GoFishCard(GoFishSuit.clubs, GoFishRank.ace),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r2),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r3),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r4),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r5),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r6),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r7),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r8),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r9),
          GoFishCard(GoFishSuit.clubs, GoFishRank.r10),
        ],
      );

      final result = _apply(
        state,
        const AskForRank(
          playerId: 'p0',
          targetPlayerId: 'p1',
          rank: GoFishRank.king,
        ),
      );

      expect(result.booksOf('p0'), contains(GoFishRank.king));
      expect(result.handOf('p0'), isNotEmpty);
      expect(result.handOf('p1'), isEmpty);
      expect(result.drawPile, hasLength(3));
      expect(result.phase, GoFishPhase.playing);

      final afterMiss = _apply(
        result,
        const AskForRank(
          playerId: 'p0',
          targetPlayerId: 'p1',
          rank: GoFishRank.r10,
        ),
      );

      expect(afterMiss.currentPlayer, 'p1');
      expect(afterMiss.handOf('p1'), isNotEmpty);
      expect(afterMiss.drawPile, isEmpty);
    });
  });

  group('end of game', () {
    test(
      'all books claimed ends the round and the highest book count wins',
      () {
        // Two players, each about to complete their last book, engineered by
        // hand so there is no search over seeds involved.
        var state = engine.createInitialState(_setup(players: 2, seed: 7));

        // Give p0 twelve complete books already and one rank away from the
        // thirteenth; give p1 the fourth card of that rank.
        final allRanks = GoFishRank.values;
        final booked = allRanks.sublist(0, 12);
        state = state.copyWith(
          books: {'p0': booked, 'p1': const []},
          hands: {
            'p0': [
              const GoFishCard(GoFishSuit.clubs, GoFishRank.king),
              const GoFishCard(GoFishSuit.hearts, GoFishRank.king),
              const GoFishCard(GoFishSuit.spades, GoFishRank.king),
            ],
            'p1': [const GoFishCard(GoFishSuit.diamonds, GoFishRank.king)],
          },
          drawPile: const [],
        );

        final result = _apply(
          state,
          AskForRank(
            playerId: 'p0',
            targetPlayerId: 'p1',
            rank: GoFishRank.king,
          ),
        );

        expect(result.phase, GoFishPhase.finished);
        expect(engine.isComplete(result), isTrue);
        expect(result.winnerIds, ['p0']);
        expect(engine.roundScores(result)['p0'], 13);
      },
    );

    test('an empty deck with nothing left askable for the next player on turn '
        'ends the round', () {
      // p0 asks p1 for aces and misses. The deck is empty, so it is a
      // plain "go fish" that finds nothing to draw and the turn passes to
      // p1 — who is left holding no aces and nothing else either, so
      // p1 cannot make any legal ask and the round has to end right there.
      var state = engine.createInitialState(_setup(players: 2, seed: 5));
      state = state.copyWith(
        hands: {
          'p0': [const GoFishCard(GoFishSuit.clubs, GoFishRank.ace)],
          'p1': const [],
        },
        drawPile: const [],
        books: {
          'p0': [GoFishRank.r2],
          'p1': const [],
        },
      );

      final result = _apply(
        state,
        AskForRank(playerId: 'p0', targetPlayerId: 'p1', rank: GoFishRank.ace),
      );

      expect(result.currentPlayer, 'p1');
      expect(result.askableRanksFor('p1'), isEmpty);
      expect(result.phase, GoFishPhase.finished);
      expect(engine.isComplete(result), isTrue);
    });

    test('askableRanksFor reports emptiness once a hand is empty', () {
      final state = engine
          .createInitialState(_setup(players: 2))
          .copyWith(hands: {'p0': const [], 'p1': const []});
      expect(state.askableRanksFor('p0'), isEmpty);
    });
  });

  group('rule #3 — the view', () {
    late GoFishState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('you see your own hand', () {
      final view = engine.viewFor(base, 'p1');
      expect(view.yourHand, base.handOf('p1'));
    });

    test("nobody else's cards appear anywhere in it", () {
      final view = engine.viewFor(base, 'p0');
      final json = engine.viewToJson(view).toString();

      for (final other in ['p1', 'p2', 'p3']) {
        for (final card in base.handOf(other)) {
          if (base.handOf('p0').contains(card)) continue; // shared duplicate n/a (52 unique cards, kept for symmetry with UNO's test)
          expect(
            json.contains('"s":"${card.suit.name}","r":"${card.rank.name}"'),
            isFalse,
            reason: "$other's $card appeared in p0's view",
          );
        }
      }
    });

    test('only the hand size of other players is visible', () {
      final view = engine.viewFor(base, 'p0');
      for (final id in base.playerOrder) {
        expect(view.handCounts[id], base.handOf(id).length);
      }
      final json = engine.viewToJson(view);
      expect(json.containsKey('hands'), isFalse);
      expect(json.containsKey('drawPile'), isFalse);
    });

    test('askable ranks are given only to whoever is on turn', () {
      expect(engine.viewFor(base, 'p0').askableRanks, isNotEmpty);
      expect(engine.viewFor(base, 'p1').askableRanks, isEmpty);
      expect(engine.viewFor(base, 'p1').yourTurn, isFalse);
    });
  });

  group('rule #4 — who may send what', () {
    test('every ask belongs to the player named in it', () {
      final base = engine.createInitialState(_setup());
      expect(
        engine.authorityOf(
          base,
          AskForRank(
            playerId: 'p2',
            targetPlayerId: 'p1',
            rank: GoFishRank.ace,
          ),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p2'),
      );
    });
  });

  group('the wire format', () {
    test('a move survives a round trip', () {
      const move = AskForRank(
        playerId: 'p0',
        targetPlayerId: 'p1',
        rank: GoFishRank.jack,
      );
      final back = engine.moveFromJson(engine.moveToJson(move));
      expect(engine.moveToJson(back), engine.moveToJson(move));
    });

    test('an unknown move type is an ArgumentError, not a crash', () {
      expect(
        () => engine.moveFromJson({'type': 'declareVictoryByShouting'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip with the hand intact', () {
      final base = engine.createInitialState(_setup());
      final view = engine.viewFor(base, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.yourHand, view.yourHand);
      expect(back.handCounts, view.handCounts);
      expect(back.askableRanks, view.askableRanks);
      expect(back.drawPileCount, view.drawPileCount);
      expect(back.currentPlayer, view.currentPlayer);
    });
  });
}
