// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/player.dart';

/// The four suits of a standard deck. Go Fish never cares which suit a card
/// is — only its [GoFishRank] matters for asking and books — but the suit is
/// kept so the deck is a genuine 52-card deck and two cards of the same rank
/// are still distinguishable in a hand.
enum GoFishSuit { clubs, diamonds, hearts, spades }

/// The thirteen ranks. Spelled `r2`–`r10` for the numbers because Dart enum
/// values cannot start with a digit, the same trick UNO uses for its numbers.
enum GoFishRank { ace, r2, r3, r4, r5, r6, r7, r8, r9, r10, jack, queen, king }

extension GoFishRankInfo on GoFishRank {
  /// Short label for display: 'A', '2'..'10', 'J', 'Q', 'K'.
  String get label => switch (this) {
    GoFishRank.ace => 'A',
    GoFishRank.jack => 'J',
    GoFishRank.queen => 'Q',
    GoFishRank.king => 'K',
    _ => '${index + 1}',
  };
}

/// One playing card. Immutable and compared by value.
class GoFishCard {
  final GoFishSuit suit;
  final GoFishRank rank;

  const GoFishCard(this.suit, this.rank);

  @override
  bool operator ==(Object other) =>
      other is GoFishCard && other.suit == suit && other.rank == rank;

  @override
  int get hashCode => Object.hash(suit, rank);

  @override
  String toString() => '${rank.label} of ${suit.name}';

  Map<String, Object?> toJson() => {'s': suit.name, 'r': rank.name};

  static GoFishCard fromJson(Map<String, Object?> json) => GoFishCard(
    GoFishSuit.values.byName(json['s']! as String),
    GoFishRank.values.byName(json['r']! as String),
  );
}

/// A standard 52-card deck: every suit crossed with every rank, once each.
List<GoFishCard> buildDeck() => [
  for (final suit in GoFishSuit.values)
    for (final rank in GoFishRank.values) GoFishCard(suit, rank),
];

/// Where the round is.
enum GoFishPhase {
  /// Asking and fishing.
  playing,

  /// All 52 cards are in books, or the deck is empty and nobody can make a
  /// legal ask any more. Scores are final.
  finished,
}

/// **House rules, decided once and written down here:**
///
///  * **Hand size.** 7 cards each for 2–4 players, 5 cards each for 5–6 —
///    the standard adjustment so a 6-player table doesn't empty the deck
///    before anyone has had a real turn.
///  * **Going again.** Asking correctly (the target has the rank) grants
///    another ask, same player, same or a different target/rank. Missing
///    ("go fish") ends the turn — *except* when the card drawn from the deck
///    is exactly the rank that was asked for, in which case this table
///    follows the common "if you catch what you fished for, go again" rule:
///    the turn continues instead of passing. This is a popular variant, not
///    the only one; it's picked here because it is the version most people
///    already know as "the real rule."
///  * **Books score immediately.** The instant a player holds all four of a
///    rank, it is laid down as a book and out of their hand for good. Books
///    are never broken.
///  * **Empty hands refill.** If laying down or handing over cards empties a
///    hand while the draw pile still has cards, that player draws a fresh
///    starting-size hand (or all remaining cards). This prevents a player
///    with no legal rank from getting stuck while cards remain in the pond.
///  * **Game end.** The round ends the moment all 13 books have been laid
///    down (all 52 cards accounted for), or the draw pile is empty and the
///    player to move holds no rank they could legally ask for (so they could
///    not even take a turn). Whoever holds more books wins; a tie stands as
///    a tie — nobody is awarded a tiebreak they didn't earn.
class GoFishState {
  final List<PlayerId> playerOrder;

  /// Each player's cards. Order is deal order, not sorted — the same
  /// "leave it alone" choice UNO makes, since a tidied hand would be a UI
  /// decision, not a rules one.
  final Map<PlayerId, List<GoFishCard>> hands;

  /// Face down. The last element is the top of the pile (what's drawn next).
  final List<GoFishCard> drawPile;

  /// Completed books, by player: which ranks they've laid down.
  final Map<PlayerId, List<GoFishRank>> books;

  final int turnIndex;

  final GoFishPhase phase;

  /// Winner(s) by book count once the round ends. More than one id means a
  /// tie.
  final List<PlayerId> winnerIds;

  /// The round's seed, so the shuffle is reproducible.
  final int seed;

  /// What the most recent ask did, for narrating the result. Null before
  /// anybody has asked.
  final GoFishAskResult? lastResult;

  const GoFishState({
    required this.playerOrder,
    required this.hands,
    required this.drawPile,
    required this.books,
    required this.turnIndex,
    required this.phase,
    required this.winnerIds,
    required this.seed,
    this.lastResult,
  });

  GoFishState copyWith({
    Map<PlayerId, List<GoFishCard>>? hands,
    List<GoFishCard>? drawPile,
    Map<PlayerId, List<GoFishRank>>? books,
    int? turnIndex,
    GoFishPhase? phase,
    List<PlayerId>? winnerIds,
    GoFishAskResult? lastResult,
  }) => GoFishState(
    playerOrder: playerOrder,
    hands: hands ?? this.hands,
    drawPile: drawPile ?? this.drawPile,
    books: books ?? this.books,
    turnIndex: turnIndex ?? this.turnIndex,
    phase: phase ?? this.phase,
    winnerIds: winnerIds ?? this.winnerIds,
    seed: seed,
    lastResult: lastResult ?? this.lastResult,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  List<GoFishCard> handOf(PlayerId id) => hands[id] ?? const [];

  List<GoFishRank> booksOf(PlayerId id) => books[id] ?? const [];

  /// Distinct ranks [id] currently holds at least one of — the only ranks
  /// they may legally ask for.
  List<GoFishRank> askableRanksFor(PlayerId id) => [
    for (final rank in GoFishRank.values)
      if (handOf(id).any((c) => c.rank == rank)) rank,
  ];

  /// True once every one of the 13 ranks has been laid down as a book by
  /// somebody.
  bool get allBooksClaimed =>
      books.values.fold(0, (sum, b) => sum + b.length) ==
      GoFishRank.values.length;

  int bookCountOf(PlayerId id) => booksOf(id).length;
}

/// Everything a player can do.
sealed class GoFishMove {
  const GoFishMove();
}

/// Ask [targetPlayerId] for every card they hold of [rank]. The asker must
/// currently hold at least one card of [rank] themselves — you cannot fish
/// for a rank you don't already have a foothold in.
final class AskForRank extends GoFishMove {
  final PlayerId playerId;
  final PlayerId targetPlayerId;
  final GoFishRank rank;

  const AskForRank({
    required this.playerId,
    required this.targetPlayerId,
    required this.rank,
  });
}

/// What one player is allowed to know.
///
/// No `hands` map beyond your own, no `drawPile` contents — only your cards,
/// how many cards everyone else holds, and the public books. Same shape as
/// [UnoView]'s guarantee: the secret is the hand, and this is the one place
/// it is allowed to leak, to its own owner only.
class GoFishView {
  final GoFishPhase phase;

  /// Your cards, in your order.
  final List<GoFishCard> yourHand;

  /// Distinct ranks you can legally ask for right now.
  final List<GoFishRank> askableRanks;

  final PlayerId currentPlayer;
  final bool yourTurn;

  /// How many cards each player holds, you included.
  final Map<PlayerId, int> handCounts;

  /// Completed books, by player.
  final Map<PlayerId, List<GoFishRank>> books;

  final List<PlayerId> playerOrder;
  final int drawPileCount;

  /// The result of the most recent ask, for the "You got two Kings!" /
  /// "Go fish!" message. Null before anybody has asked.
  final GoFishAskResult? lastResult;

  // --- Only populated once the round is over ---
  final List<PlayerId>? winnerIds;

  const GoFishView({
    required this.phase,
    required this.yourHand,
    required this.askableRanks,
    required this.currentPlayer,
    required this.yourTurn,
    required this.handCounts,
    required this.books,
    required this.playerOrder,
    required this.drawPileCount,
    this.lastResult,
    this.winnerIds,
  });
}

/// A record of what just happened on the last [AskForRank], so the screen can
/// narrate it without recomputing anything itself.
class GoFishAskResult {
  final PlayerId askerId;
  final PlayerId targetId;
  final GoFishRank rank;

  /// True if the target had the rank and handed cards over.
  final bool hit;

  /// How many cards changed hands (0 on a miss).
  final int cardsTransferred;

  /// True if the miss led to a "go fish" draw that happened to be the same
  /// rank, so the asker goes again.
  final bool caughtOnFish;

  const GoFishAskResult({
    required this.askerId,
    required this.targetId,
    required this.rank,
    required this.hit,
    required this.cardsTransferred,
    required this.caughtOnFish,
  });

  Map<String, Object?> toJson() => {
    'askerId': askerId,
    'targetId': targetId,
    'rank': rank.name,
    'hit': hit,
    'cardsTransferred': cardsTransferred,
    'caughtOnFish': caughtOnFish,
  };

  static GoFishAskResult fromJson(Map<String, Object?> json) => GoFishAskResult(
    askerId: json['askerId']! as PlayerId,
    targetId: json['targetId']! as PlayerId,
    rank: GoFishRank.values.byName(json['rank']! as String),
    hit: json['hit']! as bool,
    cardsTransferred: json['cardsTransferred']! as int,
    caughtOnFish: json['caughtOnFish']! as bool,
  );
}

/// Hand size for a given table size. 5 cards each once there are 5 or more
/// players, 7 otherwise — the standard house adjustment.
int handSizeFor(int playerCount) => playerCount >= 5 ? 5 : 7;

/// Shuffles a fresh deck using [seed], the same seeded-`Random` discipline
/// UNO's [buildDeck] shuffle follows, so a round is fully reproducible and a
/// client can never claim the deck came out differently.
List<GoFishCard> shuffledDeck(int seed) => buildDeck()..shuffle(Random(seed));
