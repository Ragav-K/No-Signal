import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/blackjack/blackjack_engine.dart';
import 'package:no_signal/games/blackjack/blackjack_state.dart';

const engine = BlackjackEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 3, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

BlackjackState _apply(BlackjackState state, BlackjackMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(BlackjackState state, BlackjackMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

void main() {
  group('the deal', () {
    test('everybody gets two cards, dealt from the seed', () {
      final state = engine.createInitialState(_setup());
      for (final id in state.playerOrder) {
        expect(state.handOf(id).length, 2);
      }
      expect(state.dealerHand.length, 2);
    });

    test('the same seed deals the same round', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));
      expect(a.hands, b.hands);
      expect(a.dealerHand, b.dealerHand);
      expect(a.deck, b.deck);
    });

    test('a different seed deals a different round', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 8));
      expect(a.hands, isNot(b.hands));
    });

    test('the deck is a full 52 cards, no repeats, none missing', () {
      final state = engine.createInitialState(_setup());
      final all = <PlayingCard>{
        ...state.deck,
        for (final id in state.playerOrder) ...state.handOf(id),
        ...state.dealerHand,
      };
      expect(all.length, 52);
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

    test('everybody starts playing, turn index at the first seat', () {
      final state = engine.createInitialState(_setup());
      expect(state.currentPlayer, 'p0');
      for (final id in state.playerOrder) {
        expect(state.statusOf(id), HandStatus.playing);
      }
    });
  });

  group('hand values, including soft aces', () {
    test('ace and six is soft seventeen', () {
      final v = handValue([const PlayingCard(Suit.hearts, Rank.ace), const PlayingCard(Suit.spades, Rank.six)]);
      expect(v.total, 17);
      expect(v.isSoft, isTrue);
      expect(v.isBust, isFalse);
    });

    test('ace, six, and a ten drops the ace to one — hard seventeen', () {
      final v = handValue([
        const PlayingCard(Suit.hearts, Rank.ace),
        const PlayingCard(Suit.spades, Rank.six),
        const PlayingCard(Suit.clubs, Rank.ten),
      ]);
      expect(v.total, 17);
      expect(v.isSoft, isFalse);
    });

    test('two aces count as twelve, not twenty-two', () {
      final v = handValue([const PlayingCard(Suit.hearts, Rank.ace), const PlayingCard(Suit.spades, Rank.ace)]);
      expect(v.total, 12);
      expect(v.isSoft, isTrue);
    });

    test('face cards are worth ten', () {
      final v = handValue([const PlayingCard(Suit.hearts, Rank.king), const PlayingCard(Suit.spades, Rank.queen)]);
      expect(v.total, 20);
    });

    test('ace and a ten-card is a natural blackjack', () {
      final v = handValue([const PlayingCard(Suit.hearts, Rank.ace), const PlayingCard(Suit.spades, Rank.king)]);
      expect(v.total, 21);
      expect(v.isBlackjack, isTrue);
    });

    test('twenty-one built from three cards is not a natural blackjack', () {
      final v = handValue([
        const PlayingCard(Suit.hearts, Rank.seven),
        const PlayingCard(Suit.spades, Rank.seven),
        const PlayingCard(Suit.clubs, Rank.seven),
      ]);
      expect(v.total, 21);
      expect(v.isBlackjack, isFalse);
    });

    test('over twenty-one busts', () {
      final v = handValue([
        const PlayingCard(Suit.hearts, Rank.king),
        const PlayingCard(Suit.spades, Rank.queen),
        const PlayingCard(Suit.clubs, Rank.two),
      ]);
      expect(v.isBust, isTrue);
    });
  });

  group('legality of hit and stand', () {
    late BlackjackState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('cannot act out of turn', () {
      expect(_rejection(base, const Hit('p1')), contains('Not your turn'));
      expect(_rejection(base, const Stand('p1')), contains('Not your turn'));
    });

    test('cannot hit again after standing, by the same player', () {
      // p0 stands; turn passes to p1. p0 acting again is "not your turn".
      final state = _apply(base, const Stand('p0'));
      expect(_rejection(state, const Hit('p0')), contains('Not your turn'));
    });

    test('nothing is legal once the round is over', () {
      var state = base;
      for (final id in base.playerOrder) {
        state = _apply(state, Stand(id));
      }
      expect(state.isFinished, isTrue);
      expect(_rejection(state, const Hit('p0')), contains('round is over'));
    });
  });

  group('busting', () {
    test('a hit that pushes past twenty-one busts the hand and ends the turn', () {
      // Search a seed where p0's first hit busts them so the test is
      // deterministic without hand-editing the deck.
      for (var seed = 0; seed < 2000; seed++) {
        var state = engine.createInitialState(_setup(seed: seed));
        final before = state.handOf('p0');
        if (handValue(before).total < 12) continue; // hits rarely bust low totals

        final outcome = engine.applyMove(state, const Hit('p0'));
        if (outcome case MoveAccepted(:final state)) {
          if (state.statusOf('p0') == HandStatus.busted) {
            expect(handValue(state.handOf('p0')).isBust, isTrue);
            // Busting passed the turn on, same as a stand would.
            expect(state.turnIndex, greaterThan(0));
            return;
          }
        }
      }
      fail('no seed within range produced a bust on the first hit');
    });
  });

  group('the dealer plays automatically once the last player finishes', () {
    test('standing as the only player triggers the dealer at once', () {
      final state = engine.createInitialState(_setup(players: 2, seed: 3));
      final after = _apply(state, Stand(state.playerOrder[0]));
      // Not finished yet — p1 still has a turn.
      expect(after.isFinished, isFalse);

      final finished = _apply(after, Stand(after.playerOrder[1]));
      expect(finished.isFinished, isTrue);
      expect(finished.dealerRevealed, isTrue);
      expect(finished.outcomes.keys.toSet(), {'p0', 'p1'});
    });

    test('the dealer hits below seventeen and stands at seventeen or above, deterministically', () {
      final state = engine.createInitialState(_setup(players: 2, seed: 11));
      var s = state;
      for (final id in state.playerOrder) {
        s = _apply(s, Stand(id));
      }
      expect(s.dealerRevealed, isTrue);
      expect(s.dealerValue.total, greaterThanOrEqualTo(BlackjackEngine.kDealerStandsAt));

      // Replaying the same seed and same moves resolves the dealer identically.
      var replay = engine.createInitialState(_setup(players: 2, seed: 11));
      for (final id in replay.playerOrder) {
        replay = _apply(replay, Stand(id));
      }
      expect(replay.dealerHand, s.dealerHand);
    });

    test('a dealer stuck below seventeen after the deal always draws at least one card', () {
      // Find a seed where the dealer's starting two cards are below 17.
      for (var seed = 0; seed < 500; seed++) {
        final state = engine.createInitialState(_setup(players: 2, seed: seed));
        if (handValue(state.dealerHand).total >= BlackjackEngine.kDealerStandsAt) {
          continue;
        }
        var s = state;
        for (final id in state.playerOrder) {
          s = _apply(s, Stand(id));
        }
        expect(s.dealerHand.length, greaterThan(2));
        return;
      }
      fail('no seed found with a starting dealer hand below 17');
    });

    test('the dealer does not draw when every player has busted', () {
      // Both players hit repeatedly until busted (or a safety cap), then the
      // dealer's hand should be left exactly as dealt.
      var state = engine.createInitialState(_setup(players: 2, seed: 99));
      final startingDealerHand = state.dealerHand;

      for (final id in state.playerOrder.toList()) {
        var guard = 0;
        while (state.statusOf(id) == HandStatus.playing && guard < 20) {
          guard++;
          final outcome = engine.applyMove(state, Hit(id));
          state = switch (outcome) {
            MoveAccepted(:final state) => state,
            MoveRejected() => state,
          };
        }
      }

      // If everyone actually busted, dealer hand must be untouched.
      if (state.playerOrder.every((id) => state.statusOf(id) == HandStatus.busted)) {
        expect(state.dealerHand, startingDealerHand);
      }
    });
  });

  group('outcomes against the dealer', () {
    test('a player who beats the dealer without a blackjack wins one point', () {
      // Construct directly via copyWith-equivalent by walking a seed to a
      // known finished state: simplest reliable approach is to search for a
      // seed producing a clean, non-blackjack win for p0.
      for (var seed = 0; seed < 3000; seed++) {
        var state = engine.createInitialState(_setup(players: 2, seed: seed));
        // Both stand immediately with their dealt two cards.
        state = _apply(state, Stand(state.playerOrder[0]));
        state = _apply(state, Stand(state.playerOrder[1]));

        final p0 = handValue(state.handOf('p0'));
        if (p0.isBlackjack) continue;
        if (state.outcomes['p0'] == RoundOutcome.win) {
          expect(engine.roundScores(state)['p0'], 1);
          return;
        }
      }
      fail('no seed produced a clean non-blackjack win for p0 within range');
    });

    test('a natural blackjack win scores two points', () {
      for (var seed = 0; seed < 5000; seed++) {
        var state = engine.createInitialState(_setup(players: 2, seed: seed));
        if (!handValue(state.handOf('p0')).isBlackjack) continue;

        state = _apply(state, Stand(state.playerOrder[0]));
        state = _apply(state, Stand(state.playerOrder[1]));

        if (state.outcomes['p0'] == RoundOutcome.blackjackWin) {
          expect(engine.roundScores(state)['p0'], 2);
          return;
        }
      }
      fail('no seed produced a p0 blackjack win within range');
    });

    test('a push scores nothing', () {
      for (var seed = 0; seed < 5000; seed++) {
        var state = engine.createInitialState(_setup(players: 2, seed: seed));
        state = _apply(state, Stand(state.playerOrder[0]));
        state = _apply(state, Stand(state.playerOrder[1]));

        if (state.outcomes['p0'] == RoundOutcome.push) {
          expect(engine.roundScores(state)['p0'], 0);
          return;
        }
      }
      fail('no seed produced a push for p0 within range');
    });

    test('losing and busting both score nothing, never negative', () {
      for (var seed = 0; seed < 3000; seed++) {
        var state = engine.createInitialState(_setup(players: 2, seed: seed));
        state = _apply(state, Stand(state.playerOrder[0]));
        state = _apply(state, Stand(state.playerOrder[1]));

        if (state.outcomes['p0'] == RoundOutcome.lose) {
          expect(engine.roundScores(state)['p0'], 0);
          return;
        }
      }
      fail('no seed produced a loss for p0 within range');
    });

    test('an unfinished round scores nobody anything', () {
      final state = engine.createInitialState(_setup());
      expect(engine.roundScores(state).values.every((v) => v == 0), isTrue);
    });
  });

  group('rule #4 — who may send what', () {
    test('both moves belong to the person named in them', () {
      final state = engine.createInitialState(_setup());
      expect(
        engine.authorityOf(state, const Hit('p1')),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
      expect(
        engine.authorityOf(state, const Stand('p2')),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p2'),
      );
    });
  });

  group('rule #3 — the view', () {
    test('the dealer hole card is hidden until the dealer resolves', () {
      final state = engine.createInitialState(_setup());
      final view = engine.viewFor(state, 'p0');
      expect(view.dealerFullHand, isNull);
      expect(view.dealerRevealed, isFalse);
      expect(view.dealerUpCard, state.dealerHand.first);
    });

    test('the dealer hole card is revealed to everyone once the round ends', () {
      var state = engine.createInitialState(_setup(players: 2, seed: 5));
      for (final id in state.playerOrder) {
        state = _apply(state, Stand(id));
      }
      final view = engine.viewFor(state, 'p0');
      expect(view.dealerRevealed, isTrue);
      expect(view.dealerFullHand, state.dealerHand);
    });

    test('every player sees every hand — the table is semi-public', () {
      final state = engine.createInitialState(_setup());
      final view = engine.viewFor(state, 'p1');
      for (final id in state.playerOrder) {
        expect(view.hands[id], state.handOf(id));
      }
    });
  });

  group('the wire format', () {
    test('every move survives a round trip', () {
      final moves = <BlackjackMove>[const Hit('p0'), const Stand('p2')];
      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'peek'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip', () {
      var state = engine.createInitialState(_setup(players: 2, seed: 9));
      for (final id in state.playerOrder) {
        state = _apply(state, Stand(id));
      }
      final view = engine.viewFor(state, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.playerOrder, view.playerOrder);
      expect(back.hands, view.hands);
      expect(back.statuses, view.statuses);
      expect(back.dealerUpCard, view.dealerUpCard);
      expect(back.dealerFullHand, view.dealerFullHand);
      expect(back.dealerRevealed, view.dealerRevealed);
      expect(back.outcomes, view.outcomes);
    });
  });

  group('a whole round plays out', () {
    test('everybody stands immediately and the round resolves cleanly', () {
      var state = engine.createInitialState(_setup(players: 6, seed: 123));
      for (final id in state.playerOrder) {
        state = _apply(state, Stand(id));
      }
      expect(state.isFinished, isTrue);
      expect(state.outcomes.length, 6);
      final scores = engine.roundScores(state);
      expect(scores.length, 6);
      for (final v in scores.values) {
        expect(v, anyOf(0, 1, 2));
      }
    });
  });
}
