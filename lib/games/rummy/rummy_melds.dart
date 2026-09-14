// PURE DART. No Flutter imports.
import 'dart:math';

import 'rummy_cards.dart';

/// The three things a group of cards can legally be.
enum MeldKind {
  /// Three or more in a row, one suit, nobody standing in for anybody.
  pureSequence,

  /// Three or more in a row, one suit, with jokers filling the holes.
  impureSequence,

  /// Three or four of the same rank in different suits. Jokers may fill in.
  set;

  bool get isSequence => this != MeldKind.set;

  String get label => switch (this) {
    MeldKind.pureSequence => 'pure run',
    MeldKind.impureSequence => 'run',
    MeldKind.set => 'set',
  };
}

/// The most a losing hand can cost you, however bad it is.
///
/// Without a cap, one player who never got started drags the whole scoreboard
/// around and the rest of the evening is decided by a single round.
const kMaxHandPenalty = 80;

/// What is this group of cards, if anything?
///
/// Returns null if it is not a legal meld. This is the function the whole game
/// rests on, which is why it lives on its own with nothing else in the file
/// and has more tests than any other piece of the app.
///
/// The subtle part is that a wild card is allowed to be *either* thing. If
/// sevens are wild, then 6♥ 7♥ 8♥ is a pure run — the seven is sitting in its
/// own place and standing in for nobody — while 6♥ 7♠ 8♥ is an impure one.
/// So every wild card in the group is tried both ways.
///
/// When a group reads as both a run and a set — three wild cards of one rank
/// can be either — the run wins. That is the reading worth more to the player,
/// since a hand needs two runs and no sets at all, and a wild card really can
/// sit in its own place with its partners standing in below it.
MeldKind? classifyMeld(List<RummyCard> group, Rank? wildRank) {
  if (group.length < 3) return null;

  final printed = group.whereType<PrintedJoker>().length;
  final suited = group.whereType<SuitedCard>().toList();

  // A pile of jokers is not a meld. It names no rank and no suit, so there is
  // nothing for the jokers to be standing in for.
  if (suited.isEmpty) return null;

  // Pure first, and only if there is not a printed joker in sight.
  if (printed == 0 && _isRun(suited, 0)) return MeldKind.pureSequence;

  // Which of the suited cards *could* be playing the joker.
  final flexible = [
    for (var i = 0; i < suited.length; i++)
      if (wildRank != null && suited[i].rank == wildRank) i,
  ];

  MeldKind? found;

  for (var mask = 0; mask < (1 << flexible.length); mask++) {
    final asJoker = <int>{
      for (var b = 0; b < flexible.length; b++)
        if (mask & (1 << b) != 0) flexible[b],
    };
    final naturals = [
      for (var i = 0; i < suited.length; i++)
        if (!asJoker.contains(i)) suited[i],
    ];
    if (naturals.isEmpty) continue;

    final jokers = printed + asJoker.length;

    if (_isRun(naturals, jokers)) return MeldKind.impureSequence;
    // Keep looking — a run beats a set, and another assignment might find one.
    if (_isSet(naturals, jokers, group.length)) found = MeldKind.set;
  }

  return found;
}

/// Are these naturals, plus [jokers] wild cards, three or more in a row?
bool _isRun(List<SuitedCard> naturals, int jokers) {
  if (naturals.isEmpty) return false;

  final total = naturals.length + jokers;
  if (total < 3) return false;

  final suit = naturals.first.suit;
  if (naturals.any((c) => c.suit != suit)) return false;

  // The ace plays at both ends but not round the corner, so try it low and
  // then try it high. K-A-2 fails both ways, which is the point.
  for (final aceHigh in [false, true]) {
    final values = [
      for (final c in naturals)
        c.rank == Rank.ace && aceHigh ? 14 : c.rank.index + 1,
    ];

    // Two of the same card cannot sit in one run, even from two decks.
    if (values.toSet().length != values.length) continue;

    final low = aceHigh ? 2 : 1;
    final high = aceHigh ? 14 : 13;
    final lowest = values.reduce(min);
    final highest = values.reduce(max);

    if (highest - lowest + 1 > total) continue;

    // Slide a window of `total` consecutive ranks and see whether one both
    // fits on the card and covers every natural we hold. Leftover jokers go on
    // the ends, which is why the window can be wider than the naturals span.
    final earliest = max(low, highest - total + 1);
    final latest = min(lowest, high - total + 1);
    if (earliest <= latest) return true;
  }

  return false;
}

/// Same rank, different suits, three or four of them.
bool _isSet(List<SuitedCard> naturals, int jokers, int total) {
  if (total < 3 || total > 4) return false;
  if (naturals.length + jokers != total) return false;

  final rank = naturals.first.rank;
  if (naturals.any((c) => c.rank != rank)) return false;

  // Two decks means you can be holding the same card twice. Two identical
  // kings are one king as far as a set is concerned.
  return naturals.map((c) => c.suit).toSet().length == naturals.length;
}

/// The verdict on a whole declaration.
class DeclarationResult {
  final bool valid;

  /// Plain English, shown to the player. "Group 2 is not a run or a set" is
  /// worth far more than a silent refusal — a wrong declaration is nearly
  /// always somebody having miscounted, not somebody cheating.
  final String? reason;

  /// What each group turned out to be, in the order they were given.
  final List<MeldKind?> kinds;

  const DeclarationResult({
    required this.valid,
    required this.kinds,
    this.reason,
  });
}

/// Is this arrangement a winning hand?
///
/// The two conditions everybody argues about, in one place:
///
///  * at least **two runs**, and
///  * at least one of them **pure** — no joker in it anywhere.
///
/// Sets are optional. A hand of nothing but runs is fine.
DeclarationResult checkDeclaration(
  List<List<RummyCard>> groups,
  Rank? wildRank,
) {
  final kinds = [for (final g in groups) classifyMeld(g, wildRank)];

  for (var i = 0; i < kinds.length; i++) {
    if (kinds[i] == null) {
      final shown = groups[i].map((c) => '$c').join(' ');
      return DeclarationResult(
        valid: false,
        kinds: kinds,
        reason: 'Group ${i + 1} ($shown) is not a run or a set',
      );
    }
  }

  final sequences = kinds.where((k) => k!.isSequence).length;
  final pure = kinds.where((k) => k == MeldKind.pureSequence).length;

  if (pure == 0) {
    return DeclarationResult(
      valid: false,
      kinds: kinds,
      reason: 'You need one run with no joker in it',
    );
  }
  if (sequences < 2) {
    return DeclarationResult(
      valid: false,
      kinds: kinds,
      reason: 'You need two runs, not just one',
    );
  }

  return DeclarationResult(valid: true, kinds: kinds);
}

/// What a hand costs its owner when somebody else goes out.
///
/// Not simply the sum of the cards: a player who was one card away from
/// winning should not pay the same as one who never got started. So this finds
/// the arrangement that deducts the most, under the rule everybody plays by —
/// **you may only discount your melds if you have the two runs, one of them
/// pure.** Without them, the whole hand counts.
///
/// It is a search, but a small and exact one. Every group of three to five
/// cards is checked once (a longer run always splits into shorter ones worth
/// exactly the same), and the best disjoint combination is found by working
/// through the hand one card at a time with the answers memoised. No
/// heuristics, so it cannot quietly overcharge somebody.
int bestDeadwood(List<RummyCard> hand, Rank? wildRank) {
  final n = hand.length;
  if (n == 0) return 0;

  final total = hand.fold(0, (sum, c) => sum + cardPoints(c, wildRank));

  // Candidate melds, as bit masks over the hand.
  final meldKind = <int, MeldKind>{};
  final containing = List.generate(n, (_) => <int>[]);

  for (var mask = 1; mask < (1 << n); mask++) {
    final size = _bitCount(mask);
    if (size < 3 || size > 5) continue;

    final group = [
      for (var i = 0; i < n; i++)
        if (mask & (1 << i) != 0) hand[i],
    ];
    final kind = classifyMeld(group, wildRank);
    if (kind == null) continue;

    meldKind[mask] = kind;
    for (var i = 0; i < n; i++) {
      if (mask & (1 << i) != 0) containing[i].add(mask);
    }
  }

  final points = <int, int>{};
  int pointsOf(int mask) => points.putIfAbsent(mask, () {
    var sum = 0;
    for (var i = 0; i < n; i++) {
      if (mask & (1 << i) != 0) sum += cardPoints(hand[i], wildRank);
    }
    return sum;
  });

  const unreachable = -1 << 30;
  final memo = <int, int>{};

  /// The most that can still be deducted from [remaining], given what has
  /// already been melded.
  int solve(int remaining, bool hasPure, int sequences) {
    if (remaining == 0) {
      // The gate. An arrangement without the two runs deducts nothing at all,
      // which is exactly the rule at the table.
      return (hasPure && sequences >= 2) ? 0 : unreachable;
    }

    final key = (remaining << 3) | (hasPure ? 4 : 0) | min(sequences, 2);
    final cached = memo[key];
    if (cached != null) return cached;

    // Lowest card still unaccounted for. Every arrangement either melds it or
    // leaves it in hand, so branching on it covers all of them exactly once.
    var lowest = 0;
    while (remaining & (1 << lowest) == 0) {
      lowest++;
    }

    var best = solve(remaining & ~(1 << lowest), hasPure, sequences);

    for (final mask in containing[lowest]) {
      if (mask & remaining != mask) continue;
      final kind = meldKind[mask]!;
      final rest = solve(
        remaining & ~mask,
        hasPure || kind == MeldKind.pureSequence,
        sequences + (kind.isSequence ? 1 : 0),
      );
      if (rest != unreachable) best = max(best, rest + pointsOf(mask));
    }

    memo[key] = best;
    return best;
  }

  final deducted = solve((1 << n) - 1, false, 0);
  final owed = deducted == unreachable ? total : total - deducted;

  return min(owed, kMaxHandPenalty);
}

int _bitCount(int mask) {
  var n = 0;
  var m = mask;
  while (m != 0) {
    m &= m - 1;
    n++;
  }
  return n;
}
