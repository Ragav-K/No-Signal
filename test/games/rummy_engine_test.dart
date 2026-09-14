import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/rummy/rummy_cards.dart';
import 'package:no_signal/games/rummy/rummy_engine.dart';
import 'package:no_signal/games/rummy/rummy_state.dart';

const engine = RummyEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

RummyState _apply(RummyState state, RummyMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(RummyState state, RummyMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

RummyCard c(String code) {
  if (code == 'J*') return const PrintedJoker();
  final suit = switch (code[code.length - 1]) {
    'C' => Suit.clubs,
    'D' => Suit.diamonds,
    'H' => Suit.hearts,
    'S' => Suit.spades,
    _ => throw ArgumentError('bad suit in $code'),
  };
  final rankPart = code.substring(0, code.length - 1);
  final rank = switch (rankPart) {
    'A' => Rank.ace,
    'J' => Rank.jack,
    'Q' => Rank.queen,
    'K' => Rank.king,
    _ => Rank.values[int.parse(rankPart) - 1],
  };
  return SuitedCard(suit, rank);
}

List<RummyCard> hand(String codes) => [
  for (final code in codes.split(' ')) c(code),
];

/// Give a player the hand the test is actually about.
RummyState _withHand(RummyState state, PlayerId id, List<RummyCard> cards) =>
    state.copyWith(hands: {...state.hands, id: cards});

void main() {
  group('the deal', () {
    test('all 106 cards are present and correct', () {
      final state = engine.createInitialState(_setup());

      final all = [
        ...state.drawPile,
        ...state.openPile,
        state.wildCard,
        for (final h in state.hands.values) ...h,
      ];
      expect(all.length, 106);

      final dealt = <String, int>{};
      for (final card in all) {
        dealt['$card'] = (dealt['$card'] ?? 0) + 1;
      }
      final fresh = <String, int>{};
      for (final card in buildRummyDeck()) {
        fresh['$card'] = (fresh['$card'] ?? 0) + 1;
      }
      expect(dealt, fresh);
      // Two of everything, including the jokers.
      expect(fresh['JOKER'], 2);
    });

    test('thirteen cards each, and one card face up to start', () {
      final state = engine.createInitialState(_setup(players: 6));
      for (final id in state.playerOrder) {
        expect(state.handOf(id).length, RummyEngine.kHandSize);
      }
      expect(state.openPile.length, 1);
    });

    test('the wild rank comes from the turned card', () {
      for (var seed = 0; seed < 60; seed++) {
        final state = engine.createInitialState(_setup(seed: seed));
        switch (state.wildCard) {
          case PrintedJoker():
            // A turned joker means nothing else is wild.
            expect(state.wildRank, isNull);
          case SuitedCard(:final rank):
            expect(state.wildRank, rank);
        }
      }
    });

    test('the same seed deals the same round', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));
      expect(a.handOf('p0'), b.handOf('p0'));
      expect(a.wildCard, b.wildCard);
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

  group('a turn is draw then discard', () {
    late RummyState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('drawing from the deck gives a fourteenth card', () {
      final state = _apply(base, const DrawFromDeck('p0'));
      expect(state.handOf('p0').length, 14);
      expect(state.hasDrawn, isTrue);
      expect(state.currentPlayer, 'p0');
      expect(state.drawPile.length, base.drawPile.length - 1);
    });

    test('drawing from the open pile takes the visible card', () {
      final top = base.openTop;
      final state = _apply(base, const DrawFromOpen('p0'));

      expect(state.handOf('p0').last, top);
      expect(state.openPile, isEmpty);
      expect(state.justTakenIndex, 13);
    });

    test('discarding passes the turn and shows the card', () {
      var state = _apply(base, const DrawFromDeck('p0'));
      final thrown = state.handOf('p0')[0];

      state = _apply(state, const Discard(playerId: 'p0', handIndex: 0));

      expect(state.handOf('p0').length, 13);
      expect(state.openTop, thrown);
      expect(state.currentPlayer, 'p1');
      expect(state.hasDrawn, isFalse);
    });

    test('you cannot draw twice', () {
      final state = _apply(base, const DrawFromDeck('p0'));
      expect(
        _rejection(state, const DrawFromDeck('p0')),
        contains('already picked up'),
      );
    });

    test('you cannot discard before drawing', () {
      expect(
        _rejection(base, const Discard(playerId: 'p0', handIndex: 0)),
        contains('Pick up a card first'),
      );
    });

    test('you cannot move on somebody else\'s turn', () {
      expect(
        _rejection(base, const DrawFromDeck('p2')),
        contains('Not your turn'),
      );
    });

    test('you cannot throw back the card you just picked up', () {
      final state = _apply(base, const DrawFromOpen('p0'));

      expect(
        _rejection(state, const Discard(playerId: 'p0', handIndex: 13)),
        contains('just picked up'),
      );
      // Any other card is fine.
      expect(
        engine.applyMove(state, const Discard(playerId: 'p0', handIndex: 0)),
        isA<MoveAccepted<RummyState>>(),
      );
    });

    test('a card taken from the deck may be thrown straight back', () {
      // Nobody saw it, so there is no stalling to prevent.
      final state = _apply(base, const DrawFromDeck('p0'));
      expect(state.justTakenIndex, isNull);
      expect(
        engine.applyMove(state, const Discard(playerId: 'p0', handIndex: 13)),
        isA<MoveAccepted<RummyState>>(),
      );
    });

    test('drawing an empty open pile is refused', () {
      final state = base.copyWith(openPile: const []);
      expect(
        _rejection(state, const DrawFromOpen('p0')),
        contains('open pile is empty'),
      );
    });

    test('the deck recycles the open pile when it runs out', () {
      final state = base.copyWith(
        drawPile: const [],
        openPile: hand('2C 3D 4H 5S'),
      );
      final drawn = _apply(state, const DrawFromDeck('p0'));

      expect(drawn.openPile.length, 1);
      expect(drawn.openPile.single, c('5S'));
      expect(drawn.drawPile.length, 2);
      expect(drawn.reshuffleCount, 1);
    });
  });

  group('declaring', () {
    late RummyState base;

    /// A finished hand plus one card to throw. Wild card is forced to a
    /// printed joker so nothing in the hand is accidentally wild.
    RummyState readyToWin() {
      var state = engine.createInitialState(_setup());
      state = RummyState(
        playerOrder: state.playerOrder,
        hands: state.hands,
        drawPile: state.drawPile,
        openPile: state.openPile,
        wildCard: const PrintedJoker(),
        wildRank: null,
        turnIndex: 0,
        hasDrawn: true,
        phase: RummyPhase.playing,
        reshuffleCount: 0,
        seed: state.seed,
      );
      return _withHand(
        state,
        'p0',
        // 0-2 pure run, 3-5 pure run, 6-8 set, 9-12 set, 13 the throwaway.
        hand('4H 5H 6H 9C 10C JC KD KH KS 2S 2D 2H 2C 8S'),
      );
    }

    setUp(() => base = readyToWin());

    const goodGroups = [
      [0, 1, 2],
      [3, 4, 5],
      [6, 7, 8],
      [9, 10, 11, 12],
    ];

    test('a complete hand wins the round', () {
      final state = _apply(
        base,
        const Declare(playerId: 'p0', discardIndex: 13, groups: goodGroups),
      );

      expect(state.phase, RummyPhase.finished);
      expect(state.winnerId, 'p0');
      expect(state.handOf('p0'), isEmpty);
      // The thrown card lands face up like any other discard.
      expect(state.openTop, c('8S'));
      expect(engine.isComplete(state), isTrue);
    });

    test('the winning arrangement is kept for everybody to see', () {
      final state = _apply(
        base,
        const Declare(playerId: 'p0', discardIndex: 13, groups: goodGroups),
      );
      expect(state.winningGroups, hasLength(4));
      expect(state.winningGroups!.first, hand('4H 5H 6H'));
    });

    test('a bad arrangement is refused with the reason', () {
      final reason = _rejection(
        base,
        const Declare(
          playerId: 'p0',
          discardIndex: 13,
          groups: [
            [0, 1, 6], // 4H 5H KD — nothing
            [3, 4, 5],
            [2, 7, 8],
            [9, 10, 11, 12],
          ],
        ),
      );
      expect(reason, contains('Group 1'));
      expect(reason, contains('4♥'));
    });

    test('a refused declaration changes nothing', () {
      engine.applyMove(
        base,
        const Declare(
          playerId: 'p0',
          discardIndex: 13,
          groups: [
            [0, 1, 6],
          ],
        ),
      );
      expect(base.phase, RummyPhase.playing);
      expect(base.handOf('p0').length, 14);
    });

    test('a card left out of every group is refused', () {
      final reason = _rejection(
        base,
        const Declare(
          playerId: 'p0',
          discardIndex: 13,
          groups: [
            [0, 1, 2],
            [3, 4, 5],
            [6, 7, 8],
          ],
        ),
      );
      expect(reason, contains('13 cards have to be in a group'));
    });

    test('the same card in two groups is refused', () {
      final reason = _rejection(
        base,
        const Declare(
          playerId: 'p0',
          discardIndex: 13,
          groups: [
            [0, 1, 2],
            [3, 4, 5],
            [6, 7, 8],
            [9, 10, 11, 11],
          ],
        ),
      );
      expect(reason, contains('two groups'));
    });

    test('the thrown card cannot also be melded', () {
      final reason = _rejection(
        base,
        const Declare(
          playerId: 'p0',
          discardIndex: 0,
          groups: [
            [0, 1, 2],
            [3, 4, 5],
            [6, 7, 8],
            [9, 10, 11, 12],
          ],
        ),
      );
      expect(reason, contains('cannot also be in a group'));
    });

    test('a card that is not in the hand is refused', () {
      final reason = _rejection(
        base,
        const Declare(
          playerId: 'p0',
          discardIndex: 13,
          groups: [
            [0, 1, 99],
          ],
        ),
      );
      expect(reason, contains('No card at position 99'));
    });

    test('you cannot declare before picking up', () {
      final notDrawn = base.copyWith(hasDrawn: false);
      expect(
        _rejection(
          notDrawn,
          const Declare(playerId: 'p0', discardIndex: 13, groups: goodGroups),
        ),
        contains('Pick up a card first'),
      );
    });

    test('nothing works once the round is over', () {
      final won = _apply(
        base,
        const Declare(playerId: 'p0', discardIndex: 13, groups: goodGroups),
      );
      expect(
        _rejection(won, const DrawFromDeck('p1')),
        contains('round is over'),
      );
    });
  });

  group('scoring', () {
    RummyState finished() {
      var state = engine.createInitialState(_setup(players: 3));
      state = RummyState(
        playerOrder: state.playerOrder,
        hands: state.hands,
        drawPile: state.drawPile,
        openPile: state.openPile,
        wildCard: const PrintedJoker(),
        wildRank: null,
        turnIndex: 0,
        hasDrawn: true,
        phase: RummyPhase.playing,
        reshuffleCount: 0,
        seed: state.seed,
      );
      state = _withHand(
        state,
        'p0',
        hand('4H 5H 6H 9C 10C JC KD KH KS 2S 2D 2H 2C 8S'),
      );
      // p1 is nearly there: two runs, a set, and one loose three.
      state = _withHand(
        state,
        'p1',
        hand('4S 5S 6S 9D 10D JD QH QC QS 7C 7D 7H 3C'),
      );
      // p2 has nothing that goes together.
      state = _withHand(
        state,
        'p2',
        hand('2C 4D 6H 8S 10C QD KH AS 3C 5D 7S 9H JD'),
      );

      return _apply(
        state,
        const Declare(
          playerId: 'p0',
          discardIndex: 13,
          groups: [
            [0, 1, 2],
            [3, 4, 5],
            [6, 7, 8],
            [9, 10, 11, 12],
          ],
        ),
      );
    }

    test('the winner collects what the others were caught with', () {
      final state = finished();
      final scores = engine.roundScores(state);

      // p1 is holding one loose three; p2 is over the cap.
      expect(scores['p1'], 0);
      expect(scores['p2'], 0);
      expect(scores['p0'], 3 + 80);
    });

    test('an unfinished round scores nobody anything', () {
      final state = engine.createInitialState(_setup());
      expect(engine.roundScores(state).values.every((v) => v == 0), isTrue);
    });

    test('a nearly finished hand costs far less than a hopeless one', () {
      final view = engine.viewFor(finished(), 'p0');
      expect(view.deadwood!['p1']! < view.deadwood!['p2']!, isTrue);
    });
  });

  group('rule #3 — the view', () {
    late RummyState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('you see your own hand', () {
      expect(engine.viewFor(base, 'p2').yourHand, base.handOf('p2'));
    });

    test('nobody else\'s cards are anywhere in the serialised view', () {
      final json = engine.viewToJson(engine.viewFor(base, 'p0')).toString();

      for (final other in ['p1', 'p2', 'p3']) {
        for (final card in base.handOf(other)) {
          if (base.handOf('p0').contains(card)) continue;
          if (card == base.openTop || card == base.wildCard) continue;
          expect(
            json.contains(_jsonFragment(card)),
            isFalse,
            reason: '$other\'s $card appeared in p0\'s view',
          );
        }
      }
    });

    test('the piles are counts, not lists', () {
      final json = engine.viewToJson(engine.viewFor(base, 'p0'));
      expect(json.containsKey('drawPile'), isFalse);
      expect(json.containsKey('openPile'), isFalse);
      expect(json.containsKey('hands'), isFalse);
      expect(json['drawPileCount'], isA<int>());
      expect(json['openPileCount'], isA<int>());
    });

    test('the wild card is public — everybody plays by it', () {
      for (final id in base.playerOrder) {
        expect(engine.viewFor(base, id).wildCard, base.wildCard);
        expect(engine.viewFor(base, id).wildRank, base.wildRank);
      }
    });

    test('only the player who took a card knows they cannot throw it back', () {
      final state = _apply(base, const DrawFromOpen('p0'));
      expect(engine.viewFor(state, 'p0').justTakenIndex, 13);
      // Telling anybody else would be telling them where a card sits in a
      // hand that is not theirs.
      expect(engine.viewFor(state, 'p1').justTakenIndex, isNull);
    });

    test('losers\' hands stay hidden even after the round ends', () {
      var state = base.copyWith(hasDrawn: true);
      state = _withHand(
        state,
        'p0',
        hand('4H 5H 6H 9C 10C JC KD KH KS 2S 2D 2H 2C 8S'),
      );
      state = RummyState(
        playerOrder: state.playerOrder,
        hands: state.hands,
        drawPile: state.drawPile,
        openPile: state.openPile,
        wildCard: const PrintedJoker(),
        wildRank: null,
        turnIndex: 0,
        hasDrawn: true,
        phase: RummyPhase.playing,
        reshuffleCount: 0,
        seed: state.seed,
      );
      final won = _apply(
        state,
        const Declare(
          playerId: 'p0',
          discardIndex: 13,
          groups: [
            [0, 1, 2],
            [3, 4, 5],
            [6, 7, 8],
            [9, 10, 11, 12],
          ],
        ),
      );

      final view = engine.viewFor(won, 'p1');
      // The winning hand is shown, because everybody wants to see it.
      expect(view.winningGroups, isNotNull);
      // Losing hands are a number each, and nothing more.
      expect(view.deadwood!.keys, containsAll(['p1', 'p2', 'p3']));

      final json = engine.viewToJson(view).toString();
      for (final card in won.handOf('p2')) {
        if (won.handOf('p1').contains(card)) continue;
        if (won.winningGroups!.any((g) => g.contains(card))) continue;
        if (card == won.openTop) continue;
        expect(json.contains(_jsonFragment(card)), isFalse);
      }
    });
  });

  group('rule #4 — who may send what', () {
    late RummyState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('every move belongs to the person named in it', () {
      final moves = <RummyMove>[
        const DrawFromDeck('p1'),
        const DrawFromOpen('p1'),
        const Discard(playerId: 'p1', handIndex: 0),
        const Declare(playerId: 'p1', discardIndex: 0, groups: []),
      ];
      for (final move in moves) {
        expect(
          engine.authorityOf(base, move),
          isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
        );
      }
    });
  });

  group('the wire format', () {
    late RummyState base;

    setUp(() => base = engine.createInitialState(_setup()));

    test('every move survives a round trip', () {
      final moves = <RummyMove>[
        const DrawFromDeck('p0'),
        const DrawFromOpen('p1'),
        const Discard(playerId: 'p2', handIndex: 6),
        const Declare(
          playerId: 'p3',
          discardIndex: 13,
          groups: [
            [0, 1, 2],
            [3, 4, 5, 6],
          ],
        ),
      ];
      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'peekAtTheDeck'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip, jokers and all', () {
      final state = base.copyWith(
        hands: {...base.hands, 'p0': hand('4H 5H J* AS KD')},
      );
      final view = engine.viewFor(state, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.yourHand, view.yourHand);
      expect(back.yourHand[2], const PrintedJoker());
      expect(back.wildCard, view.wildCard);
      expect(back.wildRank, view.wildRank);
      expect(back.openTop, view.openTop);
      expect(back.handCounts, view.handCounts);
      expect(back.currentPlayer, view.currentPlayer);
    });
  });

  group('a whole round plays out', () {
    test('bots draw and discard until the deck is a problem, losing no cards', () {
      // Nobody here can arrange a hand, so this is about the plumbing: turn
      // order, the two piles, and the recycle. The card count is the
      // invariant — 106, on every single turn, forever.
      var state = engine.createInitialState(_setup(seed: 9));

      for (var turn = 0; turn < 400; turn++) {
        final me = state.currentPlayer;

        final drawn = engine.applyMove(state, DrawFromDeck(me));
        state = switch (drawn) {
          MoveAccepted(state: final s) => s,
          // Deck and pile both spent. A real stalemate, and it must not throw.
          MoveRejected() => state,
        };
        if (!state.hasDrawn) break;

        state = _apply(state, Discard(playerId: me, handIndex: 0));

        final total =
            state.drawPile.length +
            state.openPile.length +
            1 + // the wild card
            state.hands.values.fold(0, (sum, h) => sum + h.length);
        expect(total, 106, reason: 'cards went missing on turn $turn');
      }
    });
  });
}

String _jsonFragment(RummyCard card) => switch (card) {
  PrintedJoker() => '"j": true',
  SuitedCard(:final suit, :final rank) => '{s: ${suit.name}, r: ${rank.name}}',
};
