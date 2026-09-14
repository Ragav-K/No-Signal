import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/games/rummy/rummy_cards.dart';
import 'package:no_signal/games/rummy/rummy_melds.dart';

/// Shorthand so a test reads like a hand of cards rather than a constructor
/// call: `c('7H')`, `c('AS')`, `c('10D')`.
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

void main() {
  group('runs', () {
    test('three in a row, one suit, is a pure run', () {
      expect(classifyMeld(hand('4H 5H 6H'), null), MeldKind.pureSequence);
    });

    test('order does not matter', () {
      expect(classifyMeld(hand('6H 4H 5H'), null), MeldKind.pureSequence);
    });

    test('a long run is still one run', () {
      expect(classifyMeld(hand('4H 5H 6H 7H 8H'), null), MeldKind.pureSequence);
    });

    test('two of them is not enough', () {
      expect(classifyMeld(hand('4H 5H'), null), isNull);
    });

    test('mixed suits is nothing', () {
      expect(classifyMeld(hand('4H 5S 6H'), null), isNull);
    });

    test('a gap is nothing without a joker to fill it', () {
      expect(classifyMeld(hand('4H 6H 7H'), null), isNull);
    });

    test('the same card twice cannot sit in a run', () {
      // Two decks, so this really can turn up in a hand.
      expect(classifyMeld(hand('5H 5H 6H'), null), isNull);
    });
  });

  group('the ace', () {
    test('runs low: A-2-3', () {
      expect(classifyMeld(hand('AS 2S 3S'), null), MeldKind.pureSequence);
    });

    test('runs high: Q-K-A', () {
      expect(classifyMeld(hand('QS KS AS'), null), MeldKind.pureSequence);
    });

    test('does not turn the corner: K-A-2', () {
      expect(classifyMeld(hand('KS AS 2S'), null), isNull);
    });

    test('a joker cannot smuggle it round the corner either', () {
      // K-A-2 with a joker in the middle is still going round the corner.
      expect(classifyMeld(hand('KS AS 2S J*'), Rank.ace), isNull);
    });
  });

  group('sets', () {
    test('three of a rank in different suits', () {
      expect(classifyMeld(hand('9C 9D 9H'), null), MeldKind.set);
    });

    test('all four suits', () {
      expect(classifyMeld(hand('9C 9D 9H 9S'), null), MeldKind.set);
    });

    test('five of a rank is not a set', () {
      // Two decks make this reachable, and it is still not a set.
      expect(classifyMeld(hand('9C 9D 9H 9S 9C'), null), isNull);
    });

    test('the same suit twice is not a set', () {
      expect(classifyMeld(hand('9C 9C 9H'), null), isNull);
    });

    test('different ranks is nothing', () {
      expect(classifyMeld(hand('9C 9D 8H'), null), isNull);
    });
  });

  group('printed jokers', () {
    test('fill a gap in a run, making it impure', () {
      expect(classifyMeld(hand('4H J* 6H'), null), MeldKind.impureSequence);
    });

    test('extend a run off the end', () {
      expect(classifyMeld(hand('4H 5H J*'), null), MeldKind.impureSequence);
    });

    test('take whichever end is free', () {
      // Q-K-joker cannot go above the king, so the joker becomes the jack.
      // The window slides to fit rather than giving up, which is right: the
      // player holding these three has a run and would be annoyed to be told
      // otherwise.
      expect(classifyMeld(hand('QH KH J*'), null), MeldKind.impureSequence);
    });

    test('cannot make a run longer than the suit', () {
      // Thirteen hearts and a joker. There is no fourteenth rank for it.
      expect(
        classifyMeld(hand('AH 2H 3H 4H 5H 6H 7H 8H 9H 10H JH QH KH J*'), null),
        isNull,
      );
    });

    test('complete a set', () {
      expect(classifyMeld(hand('9C 9D J*'), null), MeldKind.set);
    });

    test('two of them still need a real card to name the meld', () {
      // One real card is enough to fix the suit, so this reads as a run —
      // 7♣ 8♣ 9♣ with the jokers below it. A run beats a set when both fit.
      expect(classifyMeld(hand('9C J* J*'), null), MeldKind.impureSequence);

      // But nothing except jokers names nothing at all. There is no suit and
      // no rank for them to be standing in for.
      expect(classifyMeld(hand('J* J* J*'), null), isNull);
    });

    test('a run with a printed joker is never pure', () {
      expect(classifyMeld(hand('4H 5H 6H J*'), null), MeldKind.impureSequence);
    });
  });

  group('the turned wild card', () {
    test('a wild card can stand in for another', () {
      // Sevens are wild. The 7♠ is filling the hole at 5♥.
      expect(
        classifyMeld(hand('4H 7S 6H'), Rank.seven),
        MeldKind.impureSequence,
      );
    });

    test('a wild card in its own place keeps the run pure', () {
      // This is the rule people get wrong. Sevens are wild, but this seven is
      // standing in for nobody — it is a seven of hearts in a heart run.
      expect(classifyMeld(hand('6H 7H 8H'), Rank.seven), MeldKind.pureSequence);
    });

    test('a wild card of the wrong suit cannot be pure', () {
      expect(
        classifyMeld(hand('6H 7S 8H'), Rank.seven),
        MeldKind.impureSequence,
      );
    });

    test('three wild cards are a meld — and count as a run', () {
      // Sevens are wild, so this could be a set of sevens. It could also be
      // 5♣ 6♣ 7♣ with two of them standing in, and that reading is worth more
      // to the player, so it is the one taken.
      expect(
        classifyMeld(hand('7C 7D 7H'), Rank.seven),
        MeldKind.impureSequence,
      );
    });

    test('a wild card completes a set of another rank', () {
      expect(classifyMeld(hand('9C 9D 7S'), Rank.seven), MeldKind.set);
    });

    test('a run is preferred over a set when both would fit', () {
      // 7♥ could be a joker completing a set, or a card in its own run. The
      // run is the better reading and the one the player meant.
      expect(classifyMeld(hand('6H 7H 8H'), Rank.seven), MeldKind.pureSequence);
    });
  });

  group('a declaration', () {
    // A clean 13: pure run, second run, set, set.
    final good = [
      hand('4H 5H 6H'),
      hand('9C 10C JC'),
      hand('KD KH KS'),
      hand('2S 2D 2H 2C'),
    ];

    test('two runs with one pure is a win', () {
      final result = checkDeclaration(good, null);
      expect(result.valid, isTrue);
      expect(result.reason, isNull);
      expect(result.kinds, [
        MeldKind.pureSequence,
        MeldKind.pureSequence,
        MeldKind.set,
        MeldKind.set,
      ]);
    });

    test('a bad group is named and shown', () {
      final result = checkDeclaration([
        hand('4H 5H 6H'),
        hand('9C 10C JC'),
        hand('KD KH 5S'),
        hand('2S 2D 2H 2C'),
      ], null);

      expect(result.valid, isFalse);
      expect(result.reason, contains('Group 3'));
      // The cards are in the message, so the player can see what went wrong
      // without hunting through their own hand.
      expect(result.reason, contains('K♦'));
    });

    test('no pure run is refused, however good the rest is', () {
      final result = checkDeclaration([
        hand('4H 5H J*'),
        hand('9C 10C JC J*'),
        hand('KD KH KS'),
        hand('2S 2D 2H'),
      ], null);

      expect(result.valid, isFalse);
      expect(result.reason, contains('no joker in it'));
    });

    test('one run and a pile of sets is refused', () {
      final result = checkDeclaration([
        hand('4H 5H 6H'),
        hand('9C 9D 9H'),
        hand('KD KH KS'),
        hand('2S 2D 2H 2C'),
      ], null);

      expect(result.valid, isFalse);
      expect(result.reason, contains('two runs'));
    });

    test('all runs and no sets is perfectly fine', () {
      final result = checkDeclaration([
        hand('4H 5H 6H'),
        hand('9C 10C JC'),
        hand('2S 3S 4S 5S'),
        hand('7D 8D 9D'),
      ], null);

      expect(result.valid, isTrue);
    });

    test('the second run may be impure', () {
      final result = checkDeclaration([
        hand('4H 5H 6H'),
        hand('9C J* JC'),
        hand('KD KH KS'),
        hand('2S 2D 2H 2C'),
      ], null);

      expect(result.valid, isTrue);
      expect(result.kinds[1], MeldKind.impureSequence);
    });
  });

  group('what a losing hand costs', () {
    test('a hand with nothing in it pays for every card', () {
      // No runs at all, so nothing is deductible.
      final h = hand('2C 4D 6H 8S 10C QD KH AS 3C 5D 7H 9S JC');
      // 2+4+6+8+10+10+10+10+3+5+7+9+10 = 94, over the cap.
      expect(bestDeadwood(h, null), kMaxHandPenalty);
    });

    test('a nearly finished hand pays almost nothing', () {
      // Two runs, one pure, a set, and one loose card.
      final h = hand('4H 5H 6H 9C 10C JC KD KH KS 2S 2D 2H 3D');
      // Two runs, two sets, and one stray three that pairs with nothing.
      expect(bestDeadwood(h, null), 3);
    });

    test('melds count for nothing without the two runs', () {
      // Three good sets and no run anywhere. Every card counts, capped.
      final h = hand('9C 9D 9H KD KH KS 2S 2D 2H 4C 6D 8H 10S');
      expect(bestDeadwood(h, null), kMaxHandPenalty);
    });

    test('one pure run alone is not enough to start deducting', () {
      final h = hand('4H 5H 6H 9C 9D 9H KD KH KS 2S 4C 6D 8H');
      // One run, two sets. The second run is missing, so nothing comes off.
      expect(bestDeadwood(h, null), kMaxHandPenalty);
    });

    test('the search takes the arrangement that costs least', () {
      // The 6♥ can go in the run 4-5-6 or the set of sixes, and only one of
      // those choices leaves a valid hand. A greedy pass could pick wrong.
      final h = hand('4H 5H 6H 6C 6D 9C 10C JC 2S 3S 4S KD QH');

      // The obvious reading takes the heart run 4-5-6 and leaves 6♣ 6♦ K♦ Q♥
      // loose, which costs 32. Giving the 6♥ to the set of sixes instead
      // leaves 4♥ 5♥ K♦ Q♥ — 29, and still legal, because the two runs come
      // from the clubs and the spades. A greedy pass takes the first reading;
      // this one is exact.
      expect(bestDeadwood(h, null), 29);
    });

    test('a joker costs nothing even when it is left loose', () {
      expect(cardPoints(const PrintedJoker(), null), 0);
      // And so does a card of the turned rank, wherever it ends up.
      expect(cardPoints(c('7S'), Rank.seven), 0);
      expect(cardPoints(c('7S'), Rank.eight), 7);
    });

    test('jokers always find a home', () {
      final h = hand('4H 5H 6H 9C 10C JC KD KH KS 2S 2D J* J*');
      // The two jokers finish the twos into a set of four, so nothing at all
      // is left over.
      expect(bestDeadwood(h, null), 0);
    });

    test('an empty hand costs nothing', () {
      expect(bestDeadwood(const [], null), 0);
    });

    test('a finished hand costs nothing', () {
      final h = hand('4H 5H 6H 9C 10C JC KD KH KS 2S 2D 2H 2C');
      expect(bestDeadwood(h, null), 0);
    });
  });
}
