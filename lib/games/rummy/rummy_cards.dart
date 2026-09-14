// PURE DART. No Flutter imports.

/// Which rummy this is: **13-card Indian rummy**, two decks, printed jokers,
/// and a turned wild card. That is the game people actually play at home here,
/// and the one worth getting right.
library;

enum Suit { clubs, diamonds, hearts, spades }

/// Ace first, so [Rank.index] + 1 is the card's low value.
///
/// The ace is the awkward one: it runs A-2-3 at the bottom and Q-K-A at the
/// top, but never K-A-2. [runValues] is where that is handled.
enum Rank {
  ace,
  two,
  three,
  four,
  five,
  six,
  seven,
  eight,
  nine,
  ten,
  jack,
  queen,
  king,
}

extension RankInfo on Rank {
  /// What the card costs you if you are caught holding it.
  ///
  /// Numbers are face value; ace and the three face cards are ten each. So a
  /// hand full of picture cards is expensive, which is the whole reason people
  /// break them up early.
  int get points => switch (this) {
    Rank.ace || Rank.jack || Rank.queen || Rank.king => 10,
    _ => index + 1,
  };

  String get label => switch (this) {
    Rank.ace => 'A',
    Rank.jack => 'J',
    Rank.queen => 'Q',
    Rank.king => 'K',
    _ => '${index + 1}',
  };
}

extension SuitInfo on Suit {
  String get symbol => switch (this) {
    Suit.clubs => '♣',
    Suit.diamonds => '♦',
    Suit.hearts => '♥',
    Suit.spades => '♠',
  };

  bool get isRed => this == Suit.diamonds || this == Suit.hearts;
}

/// A card.
///
/// Dart note: a `sealed` hierarchy rather than a nullable suit and rank. The
/// printed joker genuinely has neither, and modelling it as
/// `SuitedCard(suit: null, rank: null)` would put a `!` on every single use.
/// This way the compiler makes each caller say what it does with a joker.
sealed class RummyCard {
  const RummyCard();

  Map<String, Object?> toJson();

  static RummyCard fromJson(Map<String, Object?> json) => json['j'] == true
      ? const PrintedJoker()
      : SuitedCard(
          Suit.values.byName(json['s']! as String),
          Rank.values.byName(json['r']! as String),
        );
}

final class SuitedCard extends RummyCard {
  final Suit suit;
  final Rank rank;

  const SuitedCard(this.suit, this.rank);

  @override
  bool operator ==(Object other) =>
      other is SuitedCard && other.suit == suit && other.rank == rank;

  @override
  int get hashCode => Object.hash(suit, rank);

  @override
  String toString() => '${rank.label}${suit.symbol}';

  @override
  Map<String, Object?> toJson() => {'s': suit.name, 'r': rank.name};
}

/// The two cards with the clown on them. Wild whatever else happens.
final class PrintedJoker extends RummyCard {
  const PrintedJoker();

  @override
  bool operator ==(Object other) => other is PrintedJoker;

  @override
  int get hashCode => 0x70CE;

  @override
  String toString() => 'JOKER';

  @override
  Map<String, Object?> toJson() => {'j': true};
}

/// Is this card wild right now?
///
/// Two ways to be wild: printed on the card, or sharing a rank with whatever
/// was turned up at the start of the round. Note the second kind is wild *and*
/// still an ordinary card — a wild five of hearts can be played as a five of
/// hearts in its own run, and that run still counts as pure.
bool isJoker(RummyCard card, Rank? wildRank) => switch (card) {
  PrintedJoker() => true,
  SuitedCard(:final rank) => wildRank != null && rank == wildRank,
};

/// Points a card costs when it is left unmatched. Jokers cost nothing.
int cardPoints(RummyCard card, Rank? wildRank) =>
    isJoker(card, wildRank) ? 0 : (card as SuitedCard).rank.points;

/// Two full decks plus two printed jokers: 106 cards.
///
/// Two decks because thirteen cards each for six players is seventy-eight, and
/// one deck cannot feed that with a draw pile left over.
List<RummyCard> buildRummyDeck() => [
  for (var deck = 0; deck < 2; deck++) ...[
    for (final suit in Suit.values)
      for (final rank in Rank.values) SuitedCard(suit, rank),
    const PrintedJoker(),
  ],
];
