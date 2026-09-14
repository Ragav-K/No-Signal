// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// The four suits of a standard deck.
enum CardSuit { clubs, diamonds, hearts, spades }

/// The thirteen ranks of a standard deck.
///
/// Spelled `two`–`ten` rather than digits because — same as UNO's `n0`–`n9` —
/// Dart enum values cannot start with a number.
enum CardRank {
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
  ace,
}

extension CardRankInfo on CardRank {
  /// Eights are wild: they go on anything and the player who plays one
  /// declares the suit that now governs play.
  bool get isEight => this == CardRank.eight;

  /// Standard Crazy Eights scoring, picked and documented here rather than
  /// left to argument at the table:
  ///
  ///  * number cards (2–7, 9, 10) are worth their face value,
  ///  * jack/queen/king are worth 10,
  ///  * ace is worth 1,
  ///  * an eight — wild, and the card everyone is desperate not to be
  ///    holding when somebody else goes out — is worth 50.
  ///
  /// The winner of a round collects the sum of these values from every
  /// opponent's hand, so a hand full of eights is the worst possible place
  /// to be caught.
  int get points => switch (this) {
    CardRank.eight => 50,
    CardRank.jack || CardRank.queen || CardRank.king => 10,
    CardRank.ace => 1,
    CardRank.two => 2,
    CardRank.three => 3,
    CardRank.four => 4,
    CardRank.five => 5,
    CardRank.six => 6,
    CardRank.seven => 7,
    CardRank.nine => 9,
    CardRank.ten => 10,
  };

  /// Short label for the face of the card.
  String get label => switch (this) {
    CardRank.jack => 'J',
    CardRank.queen => 'Q',
    CardRank.king => 'K',
    CardRank.ace => 'A',
    CardRank.two => '2',
    CardRank.three => '3',
    CardRank.four => '4',
    CardRank.five => '5',
    CardRank.six => '6',
    CardRank.seven => '7',
    CardRank.eight => '8',
    CardRank.nine => '9',
    CardRank.ten => '10',
  };
}

extension CardSuitInfo on CardSuit {
  String get label => switch (this) {
    CardSuit.clubs => 'Clubs',
    CardSuit.diamonds => 'Diamonds',
    CardSuit.hearts => 'Hearts',
    CardSuit.spades => 'Spades',
  };

  /// ♣ ♦ ♥ ♠, for a compact card face.
  String get symbol => switch (this) {
    CardSuit.clubs => '♣',
    CardSuit.diamonds => '♦',
    CardSuit.hearts => '♥',
    CardSuit.spades => '♠',
  };

  bool get isRed => this == CardSuit.hearts || this == CardSuit.diamonds;
}

/// One playing card. Immutable and compared by value — a hand is a list and
/// the deck holds no duplicates, but two nines of clubs (there is only one)
/// should still compare equal by their fields rather than by identity.
class PlayingCard {
  final CardSuit suit;
  final CardRank rank;

  const PlayingCard(this.suit, this.rank);

  bool get isEight => rank.isEight;

  @override
  bool operator ==(Object other) =>
      other is PlayingCard && other.suit == suit && other.rank == rank;

  @override
  int get hashCode => Object.hash(suit, rank);

  @override
  String toString() => '${rank.label}${suit.symbol}';

  Map<String, Object?> toJson() => {'s': suit.name, 'r': rank.name};

  static PlayingCard fromJson(Map<String, Object?> json) => PlayingCard(
    CardSuit.values.byName(json['s']! as String),
    CardRank.values.byName(json['r']! as String),
  );
}

/// Where the round is.
enum CrazyEightsPhase {
  /// Normal play.
  playing,

  /// Somebody emptied their hand. Scores are final.
  finished,
}

/// The standard 52-card deck: one of each rank in each suit.
List<PlayingCard> buildDeck() => [
  for (final suit in CardSuit.values)
    for (final rank in CardRank.values) PlayingCard(suit, rank),
];

/// The complete truth about a round. **Only the host holds one of these.**
///
/// Same shape as [UnoState] and for the same reason: this is every card in
/// every hand plus the order of the stock. Nothing outside
/// [CrazyEightsEngine.viewFor] may ever see it.
class CrazyEightsState {
  final List<PlayerId> playerOrder;

  /// Each player's cards, in the order they were drawn.
  final Map<PlayerId, List<PlayingCard>> hands;

  /// Face down. The last element is the top of the stock.
  final List<PlayingCard> drawPile;

  /// Face up. The last element is the card in play.
  final List<PlayingCard> discardPile;

  /// The suit currently in force.
  ///
  /// Usually the top card's own suit, but after an eight is played it is
  /// whatever suit the player declared — which is why this is stored rather
  /// than derived from the top card.
  final CardSuit effectiveSuit;

  final int turnIndex;

  /// True once the current player has drawn a card this turn that made a
  /// legal play available, and must now play it (or another legal card)
  /// rather than draw again.
  final bool hasDrawn;

  final CrazyEightsPhase phase;
  final PlayerId? winnerId;

  /// Bumped every time the discard pile is recycled into a fresh stock.
  final int reshuffleCount;

  /// The round's seed, carried in state so a reshuffle stays a pure function
  /// of the state it happens in.
  final int seed;

  const CrazyEightsState({
    required this.playerOrder,
    required this.hands,
    required this.drawPile,
    required this.discardPile,
    required this.effectiveSuit,
    required this.turnIndex,
    required this.hasDrawn,
    required this.phase,
    required this.reshuffleCount,
    required this.seed,
    this.winnerId,
  });

  CrazyEightsState copyWith({
    Map<PlayerId, List<PlayingCard>>? hands,
    List<PlayingCard>? drawPile,
    List<PlayingCard>? discardPile,
    CardSuit? effectiveSuit,
    int? turnIndex,
    bool? hasDrawn,
    CrazyEightsPhase? phase,
    PlayerId? winnerId,
    int? reshuffleCount,
  }) => CrazyEightsState(
    playerOrder: playerOrder,
    hands: hands ?? this.hands,
    drawPile: drawPile ?? this.drawPile,
    discardPile: discardPile ?? this.discardPile,
    effectiveSuit: effectiveSuit ?? this.effectiveSuit,
    turnIndex: turnIndex ?? this.turnIndex,
    hasDrawn: hasDrawn ?? this.hasDrawn,
    phase: phase ?? this.phase,
    winnerId: winnerId ?? this.winnerId,
    reshuffleCount: reshuffleCount ?? this.reshuffleCount,
    seed: seed,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  PlayingCard get topCard => discardPile.last;

  List<PlayingCard> handOf(PlayerId id) => hands[id] ?? const [];

  /// Play always goes round the table in the order players joined — Crazy
  /// Eights, unlike UNO, has no reverse card, so there is no direction to
  /// track.
  int seatIndexAfter(int steps) {
    final n = playerOrder.length;
    return (turnIndex + steps) % n;
  }

  /// Can [card] go on the pile right now?
  ///
  /// An eight always can. Otherwise the suit must match [effectiveSuit], or
  /// the rank must match the top card's rank. Matching against
  /// [effectiveSuit] rather than the top card's own suit is what makes a
  /// declared suit stick after an eight — the same trap as UNO's colour.
  bool canPlay(PlayingCard card) =>
      card.isEight || card.suit == effectiveSuit || card.rank == topCard.rank;

  List<int> playableIndicesFor(PlayerId id) {
    final hand = handOf(id);
    return [
      for (var i = 0; i < hand.length; i++)
        if (canPlay(hand[i])) i,
    ];
  }

  /// Whether [id] has any legal play sitting in their hand right now.
  bool hasPlayableCard(PlayerId id) => playableIndicesFor(id).isNotEmpty;
}

/// Everything a player can do.
///
/// Each move names its own sender, so the host can check it against the seat
/// a packet arrived on — see [CrazyEightsEngine.authorityOf].
sealed class CrazyEightsMove {
  const CrazyEightsMove();
}

/// Play the card at [handIndex].
///
/// The index rather than the card itself: a hand cannot hold duplicates in
/// this game (one deck, one of each card), but indexing stays consistent
/// with UNO's move shape and avoids "which seven of clubs" ambiguity if a
/// future house rule ever adds a second deck.
final class PlayCard extends CrazyEightsMove {
  final PlayerId playerId;
  final int handIndex;

  /// Required when the card at [handIndex] is an eight, ignored otherwise.
  final CardSuit? declaredSuit;

  const PlayCard({
    required this.playerId,
    required this.handIndex,
    this.declaredSuit,
  });
}

/// Draw from the stock until a legal play turns up, or the stock (and the
/// discard pile beneath it) is exhausted.
///
/// This is one atomic move rather than UNO's draw-then-play-or-pass pair,
/// because the house rule here is "keep drawing until you can go" rather
/// than "draw one and pass if it's no good" — see [CrazyEightsEngine] for why.
final class DrawCard extends CrazyEightsMove {
  final PlayerId playerId;
  const DrawCard(this.playerId);
}

/// What one player is allowed to know.
///
/// Compare against [CrazyEightsState]: no `hands` map, no `drawPile`, no
/// `discardPile` — only *your* cards, the top card everybody can see, and how
/// many cards everyone else is holding.
class CrazyEightsView {
  final CrazyEightsPhase phase;

  /// Your cards, in your order.
  final List<PlayingCard> yourHand;

  /// Which of [yourHand] you could legally put down right now. Computed by
  /// the engine so the rule lives in one place.
  final List<int> playableIndices;

  final PlayingCard topCard;
  final CardSuit effectiveSuit;

  final PlayerId currentPlayer;
  final bool yourTurn;

  /// True when you have just drawn a card that made a legal play available
  /// and must now play (any legal card, not necessarily the one just drawn).
  final bool hasDrawn;

  /// How many cards each player holds, you included.
  final Map<PlayerId, int> handCounts;

  final List<PlayerId> playerOrder;
  final int drawPileCount;

  // --- Only populated once the round is over ---
  final PlayerId? winnerId;

  /// Points the winner collected, by whose hand they came out of.
  final Map<PlayerId, int>? handPoints;

  const CrazyEightsView({
    required this.phase,
    required this.yourHand,
    required this.playableIndices,
    required this.topCard,
    required this.effectiveSuit,
    required this.currentPlayer,
    required this.yourTurn,
    required this.hasDrawn,
    required this.handCounts,
    required this.playerOrder,
    required this.drawPileCount,
    this.winnerId,
    this.handPoints,
  });
}
