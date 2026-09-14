import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/crazy_eights/crazy_eights_engine.dart';
import 'package:no_signal/games/crazy_eights/crazy_eights_state.dart';

const engine = CrazyEightsEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

CrazyEightsState _apply(CrazyEightsState state, CrazyEightsMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(CrazyEightsState state, CrazyEightsMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// Rebuild a state with a hand of our choosing.
///
/// The deal is seeded but still a shuffle, and a test that has to search a
/// thousand seeds for "somebody holding the eight of clubs" tests the
/// search, not the rule. This puts the card in the player's hand and lets
/// the test say what it means.
CrazyEightsState _withHand(
  CrazyEightsState state,
  PlayerId id,
  List<PlayingCard> hand,
) => state.copyWith(hands: {...state.hands, id: hand});

/// Rebuild a state with a chosen card face up.
CrazyEightsState _withTop(CrazyEightsState state, PlayingCard card) =>
    state.copyWith(
      discardPile: [...state.discardPile, card],
      effectiveSuit: card.suit,
    );

void main() {
  group('the deal', () {
    test('is a full 52-card deck, all of it accounted for', () {
      final state = engine.createInitialState(_setup());

      final all = [
        ...state.drawPile,
        ...state.discardPile,
        for (final hand in state.hands.values) ...hand,
      ];

      expect(all.length, 52);

      final dealt = <String, int>{};
      for (final c in all) {
        dealt['$c'] = (dealt['$c'] ?? 0) + 1;
      }
      final fresh = <String, int>{};
      for (final c in buildDeck()) {
        fresh['$c'] = (fresh['$c'] ?? 0) + 1;
      }
      expect(dealt, fresh);
    });

    test('gives everybody five cards with three or more players', () {
      final state = engine.createInitialState(_setup(players: 4));
      for (final id in state.playerOrder) {
        expect(state.handOf(id).length, CrazyEightsEngine.kHandSize);
      }
    });

    test('gives everybody seven cards heads-up', () {
      final state = engine.createInitialState(_setup(players: 2));
      for (final id in state.playerOrder) {
        expect(state.handOf(id).length, CrazyEightsEngine.kHandSizeTwoPlayer);
      }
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

  group('what may be played', () {
    late CrazyEightsState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const PlayingCard(CardSuit.hearts, CardRank.five),
      );
    });

    test('matching the suit is enough', () {
      expect(base.canPlay(const PlayingCard(CardSuit.hearts, CardRank.nine)), isTrue);
    });

    test('matching the rank is enough', () {
      expect(base.canPlay(const PlayingCard(CardSuit.clubs, CardRank.five)), isTrue);
    });

    test('matching neither is not', () {
      expect(base.canPlay(const PlayingCard(CardSuit.clubs, CardRank.nine)), isFalse);
    });

    test('an eight always goes', () {
      expect(base.canPlay(const PlayingCard(CardSuit.spades, CardRank.eight)), isTrue);
    });

    test('after an eight it is the declared suit that counts, not the card', () {
      var state = _withHand(base, 'p0', [
        const PlayingCard(CardSuit.spades, CardRank.eight),
      ]);
      state = _apply(
        state,
        const PlayCard(
          playerId: 'p0',
          handIndex: 0,
          declaredSuit: CardSuit.diamonds,
        ),
      );

      // The top card is the spade eight. Diamonds is in force because
      // somebody declared it — only the stored effective suit knows that.
      expect(state.topCard.suit, CardSuit.spades);
      expect(state.effectiveSuit, CardSuit.diamonds);
      expect(
        state.canPlay(const PlayingCard(CardSuit.diamonds, CardRank.two)),
        isTrue,
      );
      expect(state.canPlay(const PlayingCard(CardSuit.clubs, CardRank.two)), isFalse);
    });
  });

  group('turn order', () {
    late CrazyEightsState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const PlayingCard(CardSuit.hearts, CardRank.five),
      );
    });

    test('a plain card passes to the next player', () {
      final state = _apply(
        _withHand(base, 'p0', [
          const PlayingCard(CardSuit.hearts, CardRank.seven),
          const PlayingCard(CardSuit.clubs, CardRank.two),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(state.currentPlayer, 'p1');
    });

    test('play proceeds all the way round and back to the start', () {
      var state = base;
      for (var i = 0; i < 4; i++) {
        final me = state.currentPlayer;
        // Two cards each, so playing one never empties the hand and ends
        // the round early — this test is only about whose turn is next.
        state = _withHand(state, me, [
          PlayingCard(CardSuit.hearts, CardRank.values[i]),
          const PlayingCard(CardSuit.clubs, CardRank.two),
        ]);
        state = _apply(state, PlayCard(playerId: me, handIndex: 0));
      }
      expect(state.currentPlayer, 'p0');
    });
  });

  group('drawing', () {
    late CrazyEightsState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const PlayingCard(CardSuit.hearts, CardRank.five),
      );
    });

    test('draws until a legal card turns up, then stops', () {
      // p0 holds nothing playable on a hearts-5. The seeded stock will
      // eventually yield a heart or a five or an eight; either way the draw
      // must stop the moment one does, and the player must not have been
      // dealt cards forever.
      final hand = [
        const PlayingCard(CardSuit.clubs, CardRank.two),
        const PlayingCard(CardSuit.spades, CardRank.three),
      ];
      var state = _withHand(base, 'p0', hand);
      final before = state.drawPile.length;

      state = _apply(state, const DrawCard('p0'));

      expect(state.handOf('p0').length, greaterThan(hand.length));
      expect(state.drawPile.length, lessThan(before));
      expect(state.hasPlayableCard('p0'), isTrue);
      expect(state.hasDrawn, isTrue);
      // Still p0's turn — they must now play the hand they've built.
      expect(state.currentPlayer, 'p0');
    });

    test('drawing is refused if a legal play already exists', () {
      final state = _withHand(base, 'p0', [
        const PlayingCard(CardSuit.hearts, CardRank.nine),
      ]);
      expect(
        _rejection(state, const DrawCard('p0')),
        contains('already have a legal play'),
      );
    });

    test('passes the turn automatically once the stock truly runs dry', () {
      // Strip the stock and the discard pile down to nothing recyclable, and
      // give p0 a hand with no legal play at all.
      final stripped = base.copyWith(
        drawPile: const [],
        discardPile: [const PlayingCard(CardSuit.hearts, CardRank.five)],
      );
      final state = _withHand(stripped, 'p0', [
        const PlayingCard(CardSuit.clubs, CardRank.two),
      ]);

      final result = _apply(state, const DrawCard('p0'));

      expect(result.currentPlayer, 'p1');
      expect(result.hasDrawn, isFalse);
      // The hand is untouched — there was nothing left to draw at all.
      expect(result.handOf('p0'), state.handOf('p0'));
    });

    test('the stock recycles the discard pile when it runs dry mid-draw', () {
      final stacked = base.copyWith(
        drawPile: const [],
        discardPile: [
          const PlayingCard(CardSuit.clubs, CardRank.two),
          const PlayingCard(CardSuit.spades, CardRank.three),
          const PlayingCard(CardSuit.diamonds, CardRank.four),
          const PlayingCard(CardSuit.hearts, CardRank.five),
        ],
      );
      final state = _withHand(stacked, 'p0', [
        const PlayingCard(CardSuit.clubs, CardRank.nine),
      ]);

      final result = _apply(state, const DrawCard('p0'));

      // The card in play stayed on the table; the rest became the new stock.
      expect(result.topCard, const PlayingCard(CardSuit.hearts, CardRank.five));
      expect(result.reshuffleCount, 1);
    });
  });

  group('illegal moves are refused, not thrown', () {
    late CrazyEightsState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const PlayingCard(CardSuit.hearts, CardRank.five),
      );
    });

    test('playing out of turn', () {
      expect(
        _rejection(base, const PlayCard(playerId: 'p2', handIndex: 0)),
        contains('Not your turn'),
      );
    });

    test('playing a card that does not match', () {
      final state = _withHand(base, 'p0', [
        const PlayingCard(CardSuit.clubs, CardRank.nine),
      ]);
      expect(
        _rejection(state, const PlayCard(playerId: 'p0', handIndex: 0)),
        contains('does not go on'),
      );
    });

    test('playing a card that is not there', () {
      expect(
        _rejection(base, const PlayCard(playerId: 'p0', handIndex: 99)),
        contains('No card at position'),
      );
      expect(
        _rejection(base, const PlayCard(playerId: 'p0', handIndex: -1)),
        contains('No card at position'),
      );
    });

    test('an eight without a declared suit', () {
      final state = _withHand(base, 'p0', [
        const PlayingCard(CardSuit.spades, CardRank.eight),
      ]);
      expect(
        _rejection(state, const PlayCard(playerId: 'p0', handIndex: 0)),
        contains('Pick a suit'),
      );
    });

    test('anything at all once the round is over', () {
      final won = _apply(
        _withHand(base, 'p0', [const PlayingCard(CardSuit.hearts, CardRank.seven)]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(won.phase, CrazyEightsPhase.finished);
      expect(_rejection(won, const DrawCard('p1')), contains('round is over'));
    });

    test('a rejected move changes nothing at all', () {
      final before = base;
      engine.applyMove(before, const PlayCard(playerId: 'p2', handIndex: 0));

      expect(before.currentPlayer, 'p0');
      expect(before.drawPile.length, base.drawPile.length);
    });
  });

  group('winning', () {
    late CrazyEightsState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const PlayingCard(CardSuit.hearts, CardRank.five),
      );
    });

    test('the last card ends the round', () {
      final state = _apply(
        _withHand(base, 'p0', [const PlayingCard(CardSuit.hearts, CardRank.seven)]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );

      expect(state.phase, CrazyEightsPhase.finished);
      expect(state.winnerId, 'p0');
      expect(engine.isComplete(state), isTrue);
    });

    test('the winner collects the point value of everybody else\'s hand', () {
      var state = _withHand(base, 'p0', [
        const PlayingCard(CardSuit.hearts, CardRank.seven),
      ]);
      state = _withHand(state, 'p1', [
        const PlayingCard(CardSuit.clubs, CardRank.nine),
        const PlayingCard(CardSuit.diamonds, CardRank.king),
      ]);
      state = _withHand(state, 'p2', [
        const PlayingCard(CardSuit.spades, CardRank.eight),
      ]);
      state = _withHand(state, 'p3', [
        const PlayingCard(CardSuit.hearts, CardRank.ace),
      ]);

      state = _apply(state, const PlayCard(playerId: 'p0', handIndex: 0));

      // 9 + 10 + 50 + 1
      final scores = engine.roundScores(state);
      expect(scores['p0'], 70);
      expect(scores['p1'], 0);
      expect(scores['p2'], 0);
      expect(scores['p3'], 0);
    });

    test('an unfinished round scores nobody anything', () {
      final scores = engine.roundScores(base);
      expect(scores.values.every((v) => v == 0), isTrue);
    });
  });

  group('rule #3 — the view', () {
    late CrazyEightsState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const PlayingCard(CardSuit.hearts, CardRank.five),
      );
    });

    test('you see your own hand', () {
      final view = engine.viewFor(base, 'p1');
      expect(view.yourHand, base.handOf('p1'));
    });

    test('nobody else\'s cards appear anywhere in it', () {
      final view = engine.viewFor(base, 'p0');
      final json = engine.viewToJson(view).toString();

      for (final other in ['p1', 'p2', 'p3']) {
        for (final card in base.handOf(other)) {
          if (base.handOf('p0').contains(card)) continue;
          expect(
            json.contains('"s":"${card.suit.name}","r":"${card.rank.name}"'),
            isFalse,
            reason: '$other\'s $card appeared in p0\'s view',
          );
        }
      }
    });

    test('the stock is a number, never a list', () {
      final view = engine.viewFor(base, 'p0');
      expect(view.drawPileCount, base.drawPile.length);

      final json = engine.viewToJson(view);
      expect(json.containsKey('drawPile'), isFalse);
      expect(json['drawPileCount'], isA<int>());
    });

    test('hand sizes are public, hand contents are not', () {
      final view = engine.viewFor(base, 'p0');
      for (final id in base.playerOrder) {
        expect(view.handCounts[id], base.handOf(id).length);
      }
    });

    test('playable indices are given only to whoever is on turn', () {
      final state = _withHand(base, 'p0', [
        const PlayingCard(CardSuit.hearts, CardRank.nine),
      ]);
      expect(engine.viewFor(state, 'p0').playableIndices, isNotEmpty);
      // Not because p1 has nothing playable — because it is not their turn.
      expect(engine.viewFor(state, 'p1').playableIndices, isEmpty);
      expect(engine.viewFor(state, 'p1').yourTurn, isFalse);
    });

    test('playable indices agree with the rule', () {
      final state = _withHand(base, 'p0', [
        const PlayingCard(CardSuit.hearts, CardRank.two), // suit
        const PlayingCard(CardSuit.clubs, CardRank.nine), // neither
        const PlayingCard(CardSuit.spades, CardRank.five), // rank
        const PlayingCard(CardSuit.diamonds, CardRank.eight), // always
      ]);
      expect(engine.viewFor(state, 'p0').playableIndices, [0, 2, 3]);
    });

    test('the result is only in the view once the round is over', () {
      expect(engine.viewFor(base, 'p0').winnerId, isNull);
      expect(engine.viewFor(base, 'p0').handPoints, isNull);

      final won = _apply(
        _withHand(base, 'p0', [const PlayingCard(CardSuit.hearts, CardRank.seven)]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(engine.viewFor(won, 'p2').winnerId, 'p0');
      expect(engine.viewFor(won, 'p2').handPoints, isNotNull);
    });
  });

  group('rule #4 — who may send what', () {
    late CrazyEightsState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('every move belongs to the person named in it', () {
      expect(
        engine.authorityOf(base, const PlayCard(playerId: 'p2', handIndex: 0)),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p2'),
      );
      expect(
        engine.authorityOf(base, const DrawCard('p1')),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
    });
  });

  group('the wire format', () {
    late CrazyEightsState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const PlayingCard(CardSuit.hearts, CardRank.five),
      );
    });

    test('every move survives a round trip', () {
      final moves = <CrazyEightsMove>[
        const PlayCard(playerId: 'p0', handIndex: 3),
        const PlayCard(
          playerId: 'p1',
          handIndex: 0,
          declaredSuit: CardSuit.spades,
        ),
        const DrawCard('p2'),
      ];

      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is an ArgumentError, not a crash', () {
      expect(
        () => engine.moveFromJson({'type': 'declareVictoryByShouting'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip with the hand intact', () {
      final view = engine.viewFor(base, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.yourHand, view.yourHand);
      expect(back.topCard, view.topCard);
      expect(back.effectiveSuit, view.effectiveSuit);
      expect(back.handCounts, view.handCounts);
      expect(back.playableIndices, view.playableIndices);
      expect(back.drawPileCount, view.drawPileCount);
      expect(back.currentPlayer, view.currentPlayer);
    });

    test('a finished view carries the result across', () {
      final won = _apply(
        _withHand(base, 'p0', [const PlayingCard(CardSuit.hearts, CardRank.seven)]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      final back = engine.viewFromJson(
        engine.viewToJson(engine.viewFor(won, 'p1')),
      );

      expect(back.phase, CrazyEightsPhase.finished);
      expect(back.winnerId, 'p0');
      expect(back.handPoints, isNotNull);
    });
  });

  group('a whole round plays out', () {
    test('four players, random legal moves, somebody wins', () {
      var state = engine.createInitialState(_setup(seed: 3));
      var turns = 0;

      while (state.phase == CrazyEightsPhase.playing && turns < 4000) {
        turns++;
        final me = state.currentPlayer;
        final playable = state.playableIndicesFor(me);

        if (playable.isNotEmpty) {
          final card = state.handOf(me)[playable.first];
          state = _apply(
            state,
            PlayCard(
              playerId: me,
              handIndex: playable.first,
              declaredSuit: card.isEight ? CardSuit.hearts : null,
            ),
          );
        } else {
          state = _apply(state, DrawCard(me));
        }

        // The card count is the invariant that matters: nothing may be
        // conjured up or quietly dropped, on any turn.
        final total =
            state.drawPile.length +
            state.discardPile.length +
            state.hands.values.fold(0, (sum, h) => sum + h.length);
        expect(total, 52, reason: 'cards went missing on turn $turns');
      }

      expect(state.phase, CrazyEightsPhase.finished);
      expect(state.winnerId, isNotNull);
      expect(state.handOf(state.winnerId!), isEmpty);
    });
  });
}
