import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/uno/uno_engine.dart';
import 'package:no_signal/games/uno/uno_state.dart';

const engine = UnoEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

UnoState _apply(UnoState state, UnoMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(UnoState state, UnoMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// Rebuild a state with a hand of our choosing.
///
/// UNO deals at random, and a test that has to search a thousand seeds for
/// "somebody holding a red skip" tests the search, not the rule. This puts the
/// card in the player's hand and lets the test say what it means.
UnoState _withHand(UnoState state, PlayerId id, List<UnoCard> hand) =>
    state.copyWith(hands: {...state.hands, id: hand});

/// Rebuild a state with a chosen card face up.
UnoState _withTop(UnoState state, UnoCard card) => state.copyWith(
  discardPile: [...state.discardPile, card],
  activeColour: card.colour,
);

void main() {
  group('the deal', () {
    test('is a full 108-card deck, all of it accounted for', () {
      final state = engine.createInitialState(_setup());

      final all = [
        ...state.drawPile,
        ...state.discardPile,
        for (final hand in state.hands.values) ...hand,
      ];

      expect(all.length, 108);

      // And it is the *right* 108 — same multiset as a fresh deck, so no card
      // was duplicated or lost on the way out of the shuffle.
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

    test('gives everybody seven cards', () {
      final state = engine.createInitialState(_setup(players: 6));
      for (final id in state.playerOrder) {
        expect(state.handOf(id).length, UnoEngine.kHandSize);
      }
    });

    test('never opens on an action card', () {
      // Every seed, not just a lucky one — the flip loop has to keep going
      // until it finds a number no matter what the shuffle hands it.
      for (var seed = 0; seed < 200; seed++) {
        final state = engine.createInitialState(_setup(seed: seed));
        expect(
          state.topCard.rank.isNumber,
          isTrue,
          reason: 'seed $seed opened on ${state.topCard}',
        );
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
        () => engine.createInitialState(_setup(players: 9)),
        throwsArgumentError,
      );
    });
  });

  group('what may be played', () {
    late UnoState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const UnoCard(UnoColour.red, UnoRank.n5),
      );
    });

    test('matching the colour is enough', () {
      expect(base.canPlay(const UnoCard(UnoColour.red, UnoRank.n9)), isTrue);
    });

    test('matching the rank is enough', () {
      expect(base.canPlay(const UnoCard(UnoColour.blue, UnoRank.n5)), isTrue);
    });

    test('matching neither is not', () {
      expect(base.canPlay(const UnoCard(UnoColour.blue, UnoRank.n9)), isFalse);
    });

    test('a wild always goes', () {
      expect(base.canPlay(const UnoCard(UnoColour.wild, UnoRank.wild)), isTrue);
      expect(
        base.canPlay(const UnoCard(UnoColour.wild, UnoRank.wildDrawFour)),
        isTrue,
      );
    });

    test('after a wild it is the chosen colour that counts, not the card', () {
      var state = _withHand(base, 'p0', [
        const UnoCard(UnoColour.wild, UnoRank.wild),
      ]);
      state = _apply(
        state,
        const PlayCard(
          playerId: 'p0',
          handIndex: 0,
          chosenColour: UnoColour.green,
        ),
      );

      // The top card is a wild — colourless. Green is in force because
      // somebody said so, and only the stored active colour knows that.
      expect(state.topCard.colour, UnoColour.wild);
      expect(state.activeColour, UnoColour.green);
      expect(state.canPlay(const UnoCard(UnoColour.green, UnoRank.n2)), isTrue);
      expect(state.canPlay(const UnoCard(UnoColour.red, UnoRank.n2)), isFalse);
    });
  });

  group('turn order', () {
    late UnoState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const UnoCard(UnoColour.red, UnoRank.n5),
      );
    });

    test('a plain card passes to the next player', () {
      final state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.n7),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(state.currentPlayer, 'p1');
    });

    test('a skip jumps one', () {
      final state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.skip),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(state.currentPlayer, 'p2');
    });

    test('a reverse turns the table around', () {
      final state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.reverse),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(state.direction, -1);
      // Backwards from seat 0 is the last seat.
      expect(state.currentPlayer, 'p3');
    });

    test('with two players a reverse acts as a skip', () {
      final two = _withTop(
        engine.createInitialState(_setup(players: 2)),
        const UnoCard(UnoColour.red, UnoRank.n5),
      );
      final state = _apply(
        _withHand(two, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.reverse),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      // There is nobody to reverse past, so p0 simply goes again.
      expect(state.currentPlayer, 'p0');
    });

    test('a draw two hits the next player and skips them', () {
      final before = _withHand(base, 'p0', [
        const UnoCard(UnoColour.red, UnoRank.drawTwo),
        const UnoCard(UnoColour.blue, UnoRank.n1),
      ]);
      final p1Before = before.handOf('p1').length;

      final state = _apply(
        before,
        const PlayCard(playerId: 'p0', handIndex: 0),
      );

      expect(state.handOf('p1').length, p1Before + 2);
      expect(state.currentPlayer, 'p2');
    });

    test('a wild draw four hits the next player for four', () {
      final before = _withHand(base, 'p0', [
        const UnoCard(UnoColour.wild, UnoRank.wildDrawFour),
        const UnoCard(UnoColour.blue, UnoRank.n1),
      ]);
      final p1Before = before.handOf('p1').length;

      final state = _apply(
        before,
        const PlayCard(
          playerId: 'p0',
          handIndex: 0,
          chosenColour: UnoColour.yellow,
        ),
      );

      expect(state.handOf('p1').length, p1Before + 4);
      expect(state.activeColour, UnoColour.yellow);
      expect(state.currentPlayer, 'p2');
    });

    test('a reversed draw two hits the player it is now facing', () {
      // Reverse first, so play is going backwards, then a draw two must land
      // on p3 and not on p1. This is the direction bug worth having a test for.
      var state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.reverse),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(state.currentPlayer, 'p3');

      final p2Before = state.handOf('p2').length;
      state = _apply(
        _withHand(state, 'p3', [
          const UnoCard(UnoColour.red, UnoRank.drawTwo),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p3', handIndex: 0),
      );

      expect(state.handOf('p2').length, p2Before + 2);
      expect(state.currentPlayer, 'p1');
    });
  });

  group('drawing and passing', () {
    late UnoState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const UnoCard(UnoColour.red, UnoRank.n5),
      );
    });

    test('drawing takes one card and keeps the turn', () {
      final before = base.handOf('p0').length;
      final state = _apply(base, const DrawCard('p0'));

      expect(state.handOf('p0').length, before + 1);
      expect(state.currentPlayer, 'p0');
      expect(state.hasDrawn, isTrue);
    });

    test('you cannot draw twice in one turn', () {
      final state = _apply(base, const DrawCard('p0'));
      expect(
        _rejection(state, const DrawCard('p0')),
        contains('already drawn'),
      );
    });

    test('passing without drawing is refused', () {
      expect(_rejection(base, const PassTurn('p0')), contains('Draw a card'));
    });

    test('passing after drawing moves on', () {
      var state = _apply(base, const DrawCard('p0'));
      state = _apply(state, const PassTurn('p0'));

      expect(state.currentPlayer, 'p1');
      expect(state.hasDrawn, isFalse);
    });

    test('the drawn card can be played straight away', () {
      var state = _apply(base, const DrawCard('p0'));
      final drawn = state.handOf('p0').last;

      if (state.canPlay(drawn)) {
        state = _apply(
          state,
          PlayCard(
            playerId: 'p0',
            handIndex: state.handOf('p0').length - 1,
            chosenColour: drawn.isWild ? UnoColour.red : null,
          ),
        );
        expect(state.topCard, drawn);
      }
    });

    test('the deck recycles the discard pile when it runs dry', () {
      // Empty the draw pile by hand and leave a stack of played cards under
      // the top one. Drawing has to turn those over rather than give up.
      final stacked = base.copyWith(
        drawPile: const [],
        discardPile: [
          const UnoCard(UnoColour.blue, UnoRank.n1),
          const UnoCard(UnoColour.green, UnoRank.n2),
          const UnoCard(UnoColour.yellow, UnoRank.n3),
          const UnoCard(UnoColour.red, UnoRank.n5),
        ],
      );

      final state = _apply(stacked, const DrawCard('p0'));

      // The card in play stayed on the table; the three underneath became the
      // new draw pile, less the one just taken.
      expect(state.topCard, const UnoCard(UnoColour.red, UnoRank.n5));
      expect(state.discardPile.length, 1);
      expect(state.drawPile.length, 2);
      expect(state.reshuffleCount, 1);
    });

    test('an empty table refuses the draw instead of crashing', () {
      final stripped = base.copyWith(
        drawPile: const [],
        discardPile: [const UnoCard(UnoColour.red, UnoRank.n5)],
      );
      expect(_rejection(stripped, const DrawCard('p0')), contains('No cards'));
    });
  });

  group('illegal moves are refused, not thrown', () {
    late UnoState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const UnoCard(UnoColour.red, UnoRank.n5),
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
        const UnoCard(UnoColour.blue, UnoRank.n9),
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

    test('a wild without a colour', () {
      final state = _withHand(base, 'p0', [
        const UnoCard(UnoColour.wild, UnoRank.wild),
      ]);
      expect(
        _rejection(state, const PlayCard(playerId: 'p0', handIndex: 0)),
        contains('Pick a colour'),
      );
      expect(
        _rejection(
          state,
          const PlayCard(
            playerId: 'p0',
            handIndex: 0,
            chosenColour: UnoColour.wild,
          ),
        ),
        contains('Pick a colour'),
      );
    });

    test('anything at all once the round is over', () {
      final won = _apply(
        _withHand(base, 'p0', [const UnoCard(UnoColour.red, UnoRank.n7)]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(won.phase, UnoPhase.finished);
      expect(_rejection(won, const DrawCard('p1')), contains('round is over'));
    });

    test('a rejected move changes nothing at all', () {
      final before = base;
      engine.applyMove(before, const PlayCard(playerId: 'p2', handIndex: 0));

      expect(before.currentPlayer, 'p0');
      expect(before.handOf('p0').length, UnoEngine.kHandSize);
      expect(before.drawPile.length, base.drawPile.length);
    });
  });

  group('saying UNO', () {
    late UnoState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const UnoCard(UnoColour.red, UnoRank.n5),
      );
    });

    test('a silent player on one card can be caught', () {
      var state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.n7),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );

      expect(state.catchable, ['p0']);

      state = _apply(state, const CatchUno(callerId: 'p2', targetId: 'p0'));
      expect(state.handOf('p0').length, 1 + UnoEngine.kUnoPenalty);
      expect(state.catchable, isEmpty);
    });

    test('saying it protects you', () {
      final state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.n7),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0, callUno: true),
      );

      expect(state.saidUno, contains('p0'));
      expect(state.catchable, isEmpty);
      expect(
        _rejection(state, const CatchUno(callerId: 'p2', targetId: 'p0')),
        contains('not sitting on a silent last card'),
      );
    });

    test('catching does not move the turn on', () {
      var state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.n7),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(state.currentPlayer, 'p1');

      state = _apply(state, const CatchUno(callerId: 'p3', targetId: 'p0'));
      expect(state.currentPlayer, 'p1');
    });

    test('growing back past one card clears the call', () {
      var state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.n7),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0, callUno: true),
      );
      expect(state.saidUno, contains('p0'));

      // Round the table back to p0, who then has to draw.
      state = state.copyWith(turnIndex: 0);
      state = _apply(state, const DrawCard('p0'));

      // Two cards again, and the protection is gone — next time they get down
      // to one they have to say it again.
      expect(state.saidUno, isEmpty);
    });

    test('catching somebody who is not on one card is refused', () {
      expect(
        _rejection(base, const CatchUno(callerId: 'p1', targetId: 'p2')),
        contains('not sitting on a silent last card'),
      );
    });

    test('a caller who is not seated cannot penalise a player', () {
      final state = _apply(
        _withHand(base, 'p0', [
          const UnoCard(UnoColour.red, UnoRank.n7),
          const UnoCard(UnoColour.blue, UnoRank.n1),
        ]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );

      expect(
        _rejection(state, const CatchUno(callerId: 'intruder', targetId: 'p0')),
        contains('No such caller'),
      );
    });
  });

  group('winning', () {
    late UnoState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const UnoCard(UnoColour.red, UnoRank.n5),
      );
    });

    test('the last card ends the round', () {
      final state = _apply(
        _withHand(base, 'p0', [const UnoCard(UnoColour.red, UnoRank.n7)]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );

      expect(state.phase, UnoPhase.finished);
      expect(state.winnerId, 'p0');
      expect(engine.isComplete(state), isTrue);
    });

    test('the winner collects what everybody else is holding', () {
      var state = _withHand(base, 'p0', [
        const UnoCard(UnoColour.red, UnoRank.n7),
      ]);
      state = _withHand(state, 'p1', [
        const UnoCard(UnoColour.blue, UnoRank.n9),
        const UnoCard(UnoColour.green, UnoRank.skip),
      ]);
      state = _withHand(state, 'p2', [
        const UnoCard(UnoColour.wild, UnoRank.wildDrawFour),
      ]);
      state = _withHand(state, 'p3', [
        const UnoCard(UnoColour.yellow, UnoRank.n0),
      ]);

      state = _apply(state, const PlayCard(playerId: 'p0', handIndex: 0));

      // 9 + 20 + 50 + 0
      final scores = engine.roundScores(state);
      expect(scores['p0'], 79);
      expect(scores['p1'], 0);
      expect(scores['p2'], 0);
      expect(scores['p3'], 0);
    });

    test('an unfinished round scores nobody anything', () {
      final scores = engine.roundScores(base);
      expect(scores.values.every((v) => v == 0), isTrue);
    });

    test('a last card that is a draw two still ends it', () {
      // The winner goes out and the penalty still lands. Going out on a
      // draw-two is the meanest possible exit and it has to work.
      final before = _withHand(base, 'p0', [
        const UnoCard(UnoColour.red, UnoRank.drawTwo),
      ]);
      final state = _apply(
        before,
        const PlayCard(playerId: 'p0', handIndex: 0),
      );

      expect(state.phase, UnoPhase.finished);
      expect(state.winnerId, 'p0');
      // Nobody was made to draw, because the round was over the instant the
      // hand emptied. Documented here so the behaviour is a decision, not an
      // accident.
      expect(state.handOf('p1').length, before.handOf('p1').length);
    });
  });

  group('rule #3 — the view', () {
    late UnoState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const UnoCard(UnoColour.red, UnoRank.n5),
      );
    });

    test('you see your own hand', () {
      final view = engine.viewFor(base, 'p1');
      expect(view.yourHand, base.handOf('p1'));
    });

    test('nobody else\'s cards appear anywhere in it', () {
      final view = engine.viewFor(base, 'p0');
      final json = engine.viewToJson(view).toString();

      // The serialised view is what actually crosses the radio, so search it
      // rather than the object. Every other player's cards must be absent.
      for (final other in ['p1', 'p2', 'p3']) {
        for (final card in base.handOf(other)) {
          if (base.handOf('p0').contains(card)) continue; // a shared duplicate
          expect(
            json.contains('"c":"${card.colour.name}","r":"${card.rank.name}"'),
            isFalse,
            reason: '$other\'s $card appeared in p0\'s view',
          );
        }
      }
    });

    test('the draw pile is a number, never a list', () {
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
      expect(engine.viewFor(base, 'p0').playableIndices, isNotEmpty);
      // Not because p1 has nothing playable — because it is not their turn and
      // the answer would change before it was theirs.
      expect(engine.viewFor(base, 'p1').playableIndices, isEmpty);
      expect(engine.viewFor(base, 'p1').yourTurn, isFalse);
    });

    test('playable indices agree with the rule', () {
      final state = _withHand(base, 'p0', [
        const UnoCard(UnoColour.red, UnoRank.n1), // colour
        const UnoCard(UnoColour.blue, UnoRank.n9), // neither
        const UnoCard(UnoColour.green, UnoRank.n5), // rank
        const UnoCard(UnoColour.wild, UnoRank.wild), // always
      ]);
      expect(engine.viewFor(state, 'p0').playableIndices, [0, 2, 3]);
    });

    test('the result is only in the view once the round is over', () {
      expect(engine.viewFor(base, 'p0').winnerId, isNull);
      expect(engine.viewFor(base, 'p0').handPoints, isNull);

      final won = _apply(
        _withHand(base, 'p0', [const UnoCard(UnoColour.red, UnoRank.n7)]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      expect(engine.viewFor(won, 'p2').winnerId, 'p0');
      expect(engine.viewFor(won, 'p2').handPoints, isNotNull);
    });
  });

  group('rule #4 — who may send what', () {
    late UnoState base;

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
      expect(
        engine.authorityOf(base, const PassTurn('p3')),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p3'),
      );
      // The *caller* owns a catch, not the person being caught.
      expect(
        engine.authorityOf(
          base,
          const CatchUno(callerId: 'p1', targetId: 'p0'),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
    });

    test('there is no host-only move in UNO', () {
      final moves = <UnoMove>[
        const PlayCard(playerId: 'p0', handIndex: 0),
        const DrawCard('p0'),
        const PassTurn('p0'),
        const CatchUno(callerId: 'p0', targetId: 'p1'),
      ];
      for (final move in moves) {
        expect(engine.authorityOf(base, move), isA<AuthoredBy>());
      }
    });
  });

  group('the wire format', () {
    late UnoState base;

    setUp(() {
      base = _withTop(
        engine.createInitialState(_setup()),
        const UnoCard(UnoColour.red, UnoRank.n5),
      );
    });

    test('every move survives a round trip', () {
      final moves = <UnoMove>[
        const PlayCard(playerId: 'p0', handIndex: 3),
        const PlayCard(
          playerId: 'p1',
          handIndex: 0,
          chosenColour: UnoColour.green,
          callUno: true,
        ),
        const DrawCard('p2'),
        const PassTurn('p2'),
        const CatchUno(callerId: 'p3', targetId: 'p0'),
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
      expect(back.activeColour, view.activeColour);
      expect(back.handCounts, view.handCounts);
      expect(back.playableIndices, view.playableIndices);
      expect(back.drawPileCount, view.drawPileCount);
      expect(back.currentPlayer, view.currentPlayer);
      expect(back.direction, view.direction);
    });

    test('a finished view carries the result across', () {
      final won = _apply(
        _withHand(base, 'p0', [const UnoCard(UnoColour.red, UnoRank.n7)]),
        const PlayCard(playerId: 'p0', handIndex: 0),
      );
      final back = engine.viewFromJson(
        engine.viewToJson(engine.viewFor(won, 'p1')),
      );

      expect(back.phase, UnoPhase.finished);
      expect(back.winnerId, 'p0');
      expect(back.handPoints, isNotNull);
    });
  });

  group('a whole round plays out', () {
    test('four players, random legal moves, somebody wins', () {
      // Not a scripted round — a bot table. Every player plays their first
      // legal card, or draws and passes. If any rule can wedge the game or
      // lose a card, a few hundred turns of this will find it.
      var state = engine.createInitialState(_setup(seed: 3));
      var turns = 0;

      while (state.phase == UnoPhase.playing && turns < 2000) {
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
              chosenColour: card.isWild ? UnoColour.red : null,
              callUno: state.handOf(me).length == 2,
            ),
          );
        } else if (!state.hasDrawn) {
          final outcome = engine.applyMove(state, DrawCard(me));
          state = switch (outcome) {
            MoveAccepted(:final state) => state,
            // Deck exhausted with nothing to recycle — legitimate, stop here.
            MoveRejected() => state.copyWith(phase: UnoPhase.finished),
          };
        } else {
          state = _apply(state, PassTurn(me));
        }

        // The card count is the invariant that matters: nothing may be
        // conjured up or quietly dropped, on any turn.
        final total =
            state.drawPile.length +
            state.discardPile.length +
            state.hands.values.fold(0, (sum, h) => sum + h.length);
        expect(total, 108, reason: 'cards went missing on turn $turns');
      }

      expect(state.phase, UnoPhase.finished);
      expect(state.winnerId, isNotNull);
      expect(state.handOf(state.winnerId!), isEmpty);
    });
  });
}
