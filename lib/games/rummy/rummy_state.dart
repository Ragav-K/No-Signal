// PURE DART. No Flutter imports.
import '../../core/player.dart';
import 'rummy_cards.dart';

enum RummyPhase { playing, finished }

/// The complete truth about a round. **Only the host holds one of these.**
///
/// Thirteen cards each for up to six people, plus the order of the draw pile.
/// The same warning as UNO applies twice over here, because a rummy hand is
/// worth studying: knowing what somebody is collecting tells you exactly which
/// card never to discard.
class RummyState {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, List<RummyCard>> hands;

  /// Face down. Last element is the top.
  final List<RummyCard> drawPile;

  /// The open pile everybody can pick from. Last element is the top.
  final List<RummyCard> openPile;

  /// The card turned up at the start to set the wild rank. Kept for the
  /// screen — everybody is allowed to see it.
  final RummyCard wildCard;

  /// Every card of this rank is wild, in any suit.
  ///
  /// Null when the turned card was itself a printed joker, in which case only
  /// the two printed jokers are wild and the round is that much harder.
  final Rank? wildRank;

  final int turnIndex;

  /// A turn is draw-then-discard, so this says which half we are in.
  final bool hasDrawn;

  /// Where the card just taken off the open pile is sitting in the hand.
  ///
  /// You may not pick a card off the open pile and throw the same card back
  /// on it — without that rule two players can stall each other forever.
  final int? justTakenIndex;

  final RummyPhase phase;
  final PlayerId? winnerId;

  /// The winning arrangement, shown to everybody at the end. Nobody wants to
  /// be told they lost without being shown the hand that beat them.
  final List<List<RummyCard>>? winningGroups;

  final int reshuffleCount;
  final int seed;

  const RummyState({
    required this.playerOrder,
    required this.hands,
    required this.drawPile,
    required this.openPile,
    required this.wildCard,
    required this.wildRank,
    required this.turnIndex,
    required this.hasDrawn,
    required this.phase,
    required this.reshuffleCount,
    required this.seed,
    this.justTakenIndex,
    this.winnerId,
    this.winningGroups,
  });

  RummyState copyWith({
    Map<PlayerId, List<RummyCard>>? hands,
    List<RummyCard>? drawPile,
    List<RummyCard>? openPile,
    int? turnIndex,
    bool? hasDrawn,
    RummyPhase? phase,
    PlayerId? winnerId,
    List<List<RummyCard>>? winningGroups,
    int? reshuffleCount,
    // Nullable fields need an explicit "clear me" flag, because `null` in a
    // copyWith argument means "leave it alone".
    int? justTakenIndex,
    bool clearJustTaken = false,
  }) => RummyState(
    playerOrder: playerOrder,
    hands: hands ?? this.hands,
    drawPile: drawPile ?? this.drawPile,
    openPile: openPile ?? this.openPile,
    wildCard: wildCard,
    wildRank: wildRank,
    turnIndex: turnIndex ?? this.turnIndex,
    hasDrawn: hasDrawn ?? this.hasDrawn,
    phase: phase ?? this.phase,
    reshuffleCount: reshuffleCount ?? this.reshuffleCount,
    seed: seed,
    justTakenIndex: clearJustTaken
        ? null
        : (justTakenIndex ?? this.justTakenIndex),
    winnerId: winnerId ?? this.winnerId,
    winningGroups: winningGroups ?? this.winningGroups,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  List<RummyCard> handOf(PlayerId id) => hands[id] ?? const [];

  RummyCard? get openTop => openPile.isEmpty ? null : openPile.last;
}

/// Everything a player can do.
///
/// As in UNO, every move names its sender, and the host checks that name
/// against the connection it arrived on.
sealed class RummyMove {
  const RummyMove();
}

/// Take the top of the face-down pile. Nobody sees what you got.
final class DrawFromDeck extends RummyMove {
  final PlayerId playerId;
  const DrawFromDeck(this.playerId);
}

/// Take the top of the open pile. Everybody sees what you took, which is
/// exactly why it is a real decision.
final class DrawFromOpen extends RummyMove {
  final PlayerId playerId;
  const DrawFromOpen(this.playerId);
}

final class Discard extends RummyMove {
  final PlayerId playerId;
  final int handIndex;
  const Discard({required this.playerId, required this.handIndex});
}

/// Throw one card and show the other thirteen, arranged.
///
/// The player supplies the arrangement rather than the engine searching for
/// one. That is deliberate: arranging your hand *is* rummy, and a program that
/// finds the melds for you has quietly played the game on your behalf.
final class Declare extends RummyMove {
  final PlayerId playerId;

  /// The card being thrown away, as an index into the fourteen-card hand.
  final int discardIndex;

  /// The remaining thirteen, grouped. Indices into the same hand.
  final List<List<int>> groups;

  const Declare({
    required this.playerId,
    required this.discardIndex,
    required this.groups,
  });
}

/// What one player is allowed to know.
///
/// Your own cards, the top of the open pile, and how many cards everybody else
/// is holding — which is always thirteen until somebody wins, so it is nearly
/// decoration. What is *not* here is any part of anybody else's hand or any
/// part of the deck.
class RummyView {
  final RummyPhase phase;

  final List<RummyCard> yourHand;

  final RummyCard wildCard;
  final Rank? wildRank;

  final RummyCard? openTop;
  final int drawPileCount;
  final int openPileCount;

  final PlayerId currentPlayer;
  final bool yourTurn;
  final bool hasDrawn;

  /// The card you just took off the open pile, which you may not throw back.
  /// Only ever populated for the player who took it.
  final int? justTakenIndex;

  final Map<PlayerId, int> handCounts;
  final List<PlayerId> playerOrder;

  // --- Only populated once somebody has declared ---
  final PlayerId? winnerId;

  /// The winning hand, laid out. Everybody sees this.
  final List<List<RummyCard>>? winningGroups;

  /// What each loser's hand cost them. A number, not their cards — losing does
  /// not oblige you to show the table what you were collecting.
  final Map<PlayerId, int>? deadwood;

  const RummyView({
    required this.phase,
    required this.yourHand,
    required this.wildCard,
    required this.wildRank,
    required this.openTop,
    required this.drawPileCount,
    required this.openPileCount,
    required this.currentPlayer,
    required this.yourTurn,
    required this.hasDrawn,
    required this.handCounts,
    required this.playerOrder,
    this.justTakenIndex,
    this.winnerId,
    this.winningGroups,
    this.deadwood,
  });
}
