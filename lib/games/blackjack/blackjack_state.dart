// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// Standard French deck, no jokers — Blackjack does not use them.
enum Suit { clubs, diamonds, hearts, spades }

extension SuitInfo on Suit {
  String get symbol => switch (this) {
    Suit.clubs => '♣',
    Suit.diamonds => '♦',
    Suit.hearts => '♥',
    Suit.spades => '♠',
  };

  bool get isRed => this == Suit.diamonds || this == Suit.hearts;
}

/// Ace first, so [Rank.index] + 1 is the card's pip count for 2–10.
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
  /// A card's blackjack value, treating an ace as 1. [BlackjackHand] adds the
  /// extra 10 back on when counting an ace as 11 is legal and useful — see
  /// [handValue].
  int get hardValue => switch (this) {
    Rank.ace => 1,
    Rank.jack || Rank.queen || Rank.king => 10,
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

/// A single playing card.
class PlayingCard {
  final Suit suit;
  final Rank rank;

  const PlayingCard(this.suit, this.rank);

  @override
  bool operator ==(Object other) =>
      other is PlayingCard && other.suit == suit && other.rank == rank;

  @override
  int get hashCode => Object.hash(suit, rank);

  @override
  String toString() => '${rank.label}${suit.symbol}';

  Map<String, Object?> toJson() => {'s': suit.name, 'r': rank.name};

  static PlayingCard fromJson(Map<String, Object?> json) => PlayingCard(
    Suit.values.byName(json['s']! as String),
    Rank.values.byName(json['r']! as String),
  );
}

/// One fresh, unshuffled 52-card deck.
///
/// Two to six players at two cards each, plus a dealer who draws at most a
/// handful more, never comes close to exhausting 52 cards in a single round —
/// unlike [buildRummyDeck] this game never needs a second deck or a reshuffle
/// mid-round. A fresh deck is dealt every round straight from [seed].
List<PlayingCard> buildDeck() => [
  for (final suit in Suit.values)
    for (final rank in Rank.values) PlayingCard(suit, rank),
];

/// The 21-and-under total of a hand, with soft-ace handling worked out.
///
/// Every ace starts out counted as 11 (the "soft" value); as long as that
/// keeps the total at or under 21 it stays that way. The moment it would bust
/// the hand, aces are knocked down to 1 one at a time until the hand fits (or
/// there are no more aces to demote). [isSoft] reports whether at least one
/// ace is still being counted as 11 — the fact a player watches when deciding
/// whether hitting is safe.
class HandValue {
  final int total;
  final bool isSoft;
  final bool isBust;

  /// A blackjack: exactly two cards, an ace and a ten-value card, totalling 21.
  final bool isBlackjack;

  const HandValue({
    required this.total,
    required this.isSoft,
    required this.isBust,
    required this.isBlackjack,
  });
}

HandValue handValue(List<PlayingCard> cards) {
  var total = 0;
  var aces = 0;
  for (final c in cards) {
    total += c.rank.hardValue;
    if (c.rank == Rank.ace) aces++;
  }

  // Count one ace as 11 if the hand can stand it.
  var soft = false;
  if (aces > 0 && total + 10 <= 21) {
    total += 10;
    soft = true;
  }

  return HandValue(
    total: total,
    isSoft: soft,
    isBust: total > 21,
    isBlackjack: cards.length == 2 && total == 21,
  );
}

/// Where one player stands in the round.
enum HandStatus { playing, stood, busted }

/// How a resolved hand fared against the dealer. Null on every player until
/// the dealer has played — see [BlackjackEngine]'s doc comment on why the
/// dealer's whole turn happens in a single step.
enum RoundOutcome { win, blackjackWin, push, lose, bust }

/// The complete truth about a round: every hand, the dealer's, and whose turn
/// it is among the players. **Only the host holds one of these** once this
/// game is networked — see [BlackjackEngine] for why nothing here actually
/// needs hiding from the players themselves.
class BlackjackState {
  final List<PlayerId> playerOrder;

  /// The deck, dealt off the front as cards are drawn. What's left is what's
  /// left to draw; nothing is reshuffled mid-round.
  final List<PlayingCard> deck;

  final Map<PlayerId, List<PlayingCard>> hands;
  final Map<PlayerId, HandStatus> statuses;

  final int turnIndex;

  /// The dealer's cards. Index 0 is face up from the start; index 1 (the
  /// hole card) exists in state from the deal but is not revealed in any
  /// player's [BlackjackEngine.viewFor] output until the dealer has played.
  final List<PlayingCard> dealerHand;

  /// True once every player has stood or busted and the dealer has taken its
  /// whole turn. Before that the dealer's second card stays hidden.
  final bool dealerRevealed;

  /// Per-player result once the dealer has resolved. Empty until then.
  final Map<PlayerId, RoundOutcome> outcomes;

  final int seed;

  const BlackjackState({
    required this.playerOrder,
    required this.deck,
    required this.hands,
    required this.statuses,
    required this.turnIndex,
    required this.dealerHand,
    required this.dealerRevealed,
    required this.outcomes,
    required this.seed,
  });

  BlackjackState copyWith({
    List<PlayingCard>? deck,
    Map<PlayerId, List<PlayingCard>>? hands,
    Map<PlayerId, HandStatus>? statuses,
    int? turnIndex,
    List<PlayingCard>? dealerHand,
    bool? dealerRevealed,
    Map<PlayerId, RoundOutcome>? outcomes,
  }) => BlackjackState(
    playerOrder: playerOrder,
    deck: deck ?? this.deck,
    hands: hands ?? this.hands,
    statuses: statuses ?? this.statuses,
    turnIndex: turnIndex ?? this.turnIndex,
    dealerHand: dealerHand ?? this.dealerHand,
    dealerRevealed: dealerRevealed ?? this.dealerRevealed,
    outcomes: outcomes ?? this.outcomes,
    seed: seed,
  );

  /// Whose turn it is among the players, or null once everybody is done and
  /// only the dealer's resolution (already folded into state by this point)
  /// is left.
  PlayerId? get currentPlayer =>
      turnIndex < playerOrder.length ? playerOrder[turnIndex] : null;

  List<PlayingCard> handOf(PlayerId id) => hands[id] ?? const [];

  HandStatus statusOf(PlayerId id) => statuses[id] ?? HandStatus.playing;

  HandValue valueOf(PlayerId id) => handValue(handOf(id));

  HandValue get dealerValue => handValue(dealerHand);

  /// The round is over once the dealer has played out and every player has
  /// an outcome recorded.
  bool get isFinished => dealerRevealed;
}

/// Everything a player can do. Two moves only — the dealer is not a player
/// and never receives one; see [BlackjackEngine] for how it plays instead.
sealed class BlackjackMove {
  const BlackjackMove();
}

/// Take another card.
final class Hit extends BlackjackMove {
  final PlayerId playerId;
  const Hit(this.playerId);
}

/// Take no more cards this round.
final class Stand extends BlackjackMove {
  final PlayerId playerId;
  const Stand(this.playerId);
}

/// What one player is allowed to know.
///
/// Blackjack is a semi-public game: every player's hand is dealt face up on
/// the table, same as [dealerUpCard]. The only thing genuinely secret is the
/// dealer's hole card, and that is the same secret for everybody — nobody's
/// view is more privileged than anybody else's about it. See
/// `blackjack_screen.dart` for why that means no PassPhone handover gate is
/// needed here either.
class BlackjackView {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, List<PlayingCard>> hands;
  final Map<PlayerId, HandValue> handValues;
  final Map<PlayerId, HandStatus> statuses;

  final PlayerId? currentPlayer;
  final bool yourTurn;

  /// Always the dealer's first card. The second is only here once
  /// [dealerRevealed] is true.
  final PlayingCard dealerUpCard;
  final List<PlayingCard>? dealerFullHand;
  final HandValue? dealerFinalValue;
  final bool dealerRevealed;

  final Map<PlayerId, RoundOutcome> outcomes;

  const BlackjackView({
    required this.playerOrder,
    required this.hands,
    required this.handValues,
    required this.statuses,
    required this.currentPlayer,
    required this.yourTurn,
    required this.dealerUpCard,
    required this.dealerFullHand,
    required this.dealerFinalValue,
    required this.dealerRevealed,
    required this.outcomes,
  });
}
