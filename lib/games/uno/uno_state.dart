// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// The four playing colours, plus the one every wild card wears until somebody
/// chooses for it.
enum UnoColour { red, yellow, green, blue, wild }

/// What a card does.
///
/// Numbers are spelled `n0`–`n9` because Dart enum values cannot start with a
/// digit. [rankValue] turns them back into numbers where that matters.
enum UnoRank {
  n0,
  n1,
  n2,
  n3,
  n4,
  n5,
  n6,
  n7,
  n8,
  n9,
  skip,
  reverse,
  drawTwo,
  wild,
  wildDrawFour,
}

extension UnoRankInfo on UnoRank {
  bool get isNumber => index <= UnoRank.n9.index;

  /// 0–9 for numbers, null for everything else.
  int? get number => isNumber ? index : null;

  bool get isWild => this == UnoRank.wild || this == UnoRank.wildDrawFour;

  /// Standard scoring: numbers are worth their face value, action cards 20,
  /// wilds 50. The winner collects what everybody else is still holding, so
  /// being caught with a wild in your hand is what actually hurts.
  int get points => switch (this) {
    _ when isNumber => index,
    UnoRank.skip || UnoRank.reverse || UnoRank.drawTwo => 20,
    _ => 50,
  };

  /// Short label for the face of the card.
  String get label => switch (this) {
    UnoRank.skip => 'Skip',
    UnoRank.reverse => 'Reverse',
    UnoRank.drawTwo => '+2',
    UnoRank.wild => 'Wild',
    UnoRank.wildDrawFour => 'Wild +4',
    // Everything left is a number, and its index is its face value.
    _ => '$index',
  };
}

/// One card. Immutable and compared by value, so two red sevens are the same
/// card as far as the rules are concerned — which is what you want, since a
/// hand is just a list and the deck holds duplicates.
class UnoCard {
  final UnoColour colour;
  final UnoRank rank;

  const UnoCard(this.colour, this.rank);

  bool get isWild => rank.isWild;

  @override
  bool operator ==(Object other) =>
      other is UnoCard && other.colour == colour && other.rank == rank;

  @override
  int get hashCode => Object.hash(colour, rank);

  @override
  String toString() => isWild ? rank.label : '${colour.name} ${rank.label}';

  Map<String, Object?> toJson() => {'c': colour.name, 'r': rank.name};

  static UnoCard fromJson(Map<String, Object?> json) => UnoCard(
    UnoColour.values.byName(json['c']! as String),
    UnoRank.values.byName(json['r']! as String),
  );
}

/// Where the round is.
enum UnoPhase {
  /// Normal play.
  playing,

  /// Somebody went out. Scores are final.
  finished,
}

/// The full deck: 108 cards.
///
/// One zero and two of every other number in each colour, two each of skip,
/// reverse and draw-two, then four wilds and four wild-draw-fours.
List<UnoCard> buildDeck() {
  final deck = <UnoCard>[];

  for (final colour in [
    UnoColour.red,
    UnoColour.yellow,
    UnoColour.green,
    UnoColour.blue,
  ]) {
    deck.add(UnoCard(colour, UnoRank.n0));
    for (var n = 1; n <= 9; n++) {
      final rank = UnoRank.values[n];
      deck
        ..add(UnoCard(colour, rank))
        ..add(UnoCard(colour, rank));
    }
    for (final rank in [UnoRank.skip, UnoRank.reverse, UnoRank.drawTwo]) {
      deck
        ..add(UnoCard(colour, rank))
        ..add(UnoCard(colour, rank));
    }
  }

  for (var i = 0; i < 4; i++) {
    deck.add(const UnoCard(UnoColour.wild, UnoRank.wild));
    deck.add(const UnoCard(UnoColour.wild, UnoRank.wildDrawFour));
  }

  return deck;
}

/// The complete truth about a round. **Only the host holds one of these.**
///
/// This is the state that makes architecture rule #3 matter for real. Up to
/// now the secret was a word; here it is every card in every hand plus the
/// order of the draw pile. Send this to a client and the game is simply over —
/// they would know exactly what everybody is holding and what they are about
/// to draw. Nothing outside [UnoEngine.viewFor] may ever see it.
class UnoState {
  final List<PlayerId> playerOrder;

  /// Each player's cards. Sorted only by when they were drawn — deliberately
  /// not tidied, because a hand's order is a real hint about what was picked
  /// up recently.
  final Map<PlayerId, List<UnoCard>> hands;

  /// Face down. The last element is the top of the pile.
  final List<UnoCard> drawPile;

  /// Face up. The last element is the card in play.
  final List<UnoCard> discardPile;

  /// The colour currently in force.
  ///
  /// Usually the top card's colour, but after a wild it is whatever the player
  /// chose — which is why this is stored rather than derived.
  final UnoColour activeColour;

  final int turnIndex;

  /// +1 for the roster order, -1 after a reverse.
  final int direction;

  /// Who has said "UNO" while holding one card. Cleared whenever their hand
  /// grows back past one.
  final Set<PlayerId> saidUno;

  /// True while the current player has drawn their card and may either play it
  /// or pass. Stops one player drawing the pile dry on their own turn.
  final bool hasDrawn;

  final UnoPhase phase;
  final PlayerId? winnerId;

  /// Bumped every time the discard pile is recycled, so each reshuffle uses a
  /// different but still reproducible arrangement.
  final int reshuffleCount;

  /// The round's seed, carried in state so a reshuffle stays a pure function
  /// of the state it happens in.
  final int seed;

  const UnoState({
    required this.playerOrder,
    required this.hands,
    required this.drawPile,
    required this.discardPile,
    required this.activeColour,
    required this.turnIndex,
    required this.direction,
    required this.saidUno,
    required this.hasDrawn,
    required this.phase,
    required this.reshuffleCount,
    required this.seed,
    this.winnerId,
  });

  UnoState copyWith({
    Map<PlayerId, List<UnoCard>>? hands,
    List<UnoCard>? drawPile,
    List<UnoCard>? discardPile,
    UnoColour? activeColour,
    int? turnIndex,
    int? direction,
    Set<PlayerId>? saidUno,
    bool? hasDrawn,
    UnoPhase? phase,
    PlayerId? winnerId,
    int? reshuffleCount,
  }) => UnoState(
    playerOrder: playerOrder,
    hands: hands ?? this.hands,
    drawPile: drawPile ?? this.drawPile,
    discardPile: discardPile ?? this.discardPile,
    activeColour: activeColour ?? this.activeColour,
    turnIndex: turnIndex ?? this.turnIndex,
    direction: direction ?? this.direction,
    saidUno: saidUno ?? this.saidUno,
    hasDrawn: hasDrawn ?? this.hasDrawn,
    phase: phase ?? this.phase,
    winnerId: winnerId ?? this.winnerId,
    reshuffleCount: reshuffleCount ?? this.reshuffleCount,
    seed: seed,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  UnoCard get topCard => discardPile.last;

  List<UnoCard> handOf(PlayerId id) => hands[id] ?? const [];

  /// Whose turn it is after [steps] more turns, respecting [direction].
  int turnAfter(int steps) {
    final n = playerOrder.length;
    return (turnIndex + direction * steps) % n < 0
        ? (turnIndex + direction * steps) % n + n
        : (turnIndex + direction * steps) % n;
  }

  /// Can [card] go on the pile right now?
  ///
  /// Wilds always can. Otherwise the colour must match the active colour, or
  /// the rank must match the top card's rank. Note it compares against
  /// [activeColour] and not the top card's own colour — after a wild those are
  /// different, and getting it wrong is the classic UNO implementation bug.
  bool canPlay(UnoCard card) =>
      card.isWild || card.colour == activeColour || card.rank == topCard.rank;

  List<int> playableIndicesFor(PlayerId id) {
    final hand = handOf(id);
    return [
      for (var i = 0; i < hand.length; i++)
        if (canPlay(hand[i])) i,
    ];
  }

  /// Somebody who is down to one card and never said the word.
  ///
  /// Anybody may catch them, including the player who is about to be caught —
  /// which is fine, and is how you avoid the penalty if you notice first.
  List<PlayerId> get catchable => [
    for (final id in playerOrder)
      if (handOf(id).length == 1 && !saidUno.contains(id)) id,
  ];
}

/// Everything a player can do.
///
/// Every one of these names its own sender. That is not decoration: over the
/// radio the host checks the name against the seat the packet arrived on, so a
/// client cannot play a card out of somebody else's hand. See
/// [UnoEngine.authorityOf].
sealed class UnoMove {
  const UnoMove();
}

/// Play the card at [handIndex].
///
/// The index rather than the card itself, because a hand holds duplicates and
/// "the red seven" is ambiguous when you have two of them.
final class PlayCard extends UnoMove {
  final PlayerId playerId;
  final int handIndex;

  /// Required for a wild, ignored otherwise.
  final UnoColour? chosenColour;

  /// Say the word on the way down to one card. Doing it as part of the same
  /// move is the honest version of shouting it as you slap the card down.
  final bool callUno;

  const PlayCard({
    required this.playerId,
    required this.handIndex,
    this.chosenColour,
    this.callUno = false,
  });
}

/// Take one card from the pile. You may then play it or [PassTurn].
final class DrawCard extends UnoMove {
  final PlayerId playerId;
  const DrawCard(this.playerId);
}

/// Give up the turn after drawing.
final class PassTurn extends UnoMove {
  final PlayerId playerId;
  const PassTurn(this.playerId);
}

/// Point at somebody sitting on one card in silence. They take two.
final class CatchUno extends UnoMove {
  final PlayerId callerId;
  final PlayerId targetId;
  const CatchUno({required this.callerId, required this.targetId});
}

/// What one player is allowed to know.
///
/// Compare this against [UnoState]. There is no `hands` map, no `drawPile`,
/// and no `discardPile` — only *your* cards, the top card everybody can see,
/// and how many cards everyone else is holding. The count is public because it
/// is public at a real table: you can see how many cards are in somebody's
/// hand. Which cards they are, you cannot, and neither can this view.
class UnoView {
  final UnoPhase phase;

  /// Your cards, in your order.
  final List<UnoCard> yourHand;

  /// Which of [yourHand] you could legally put down. Computed by the engine so
  /// the rule lives in exactly one place and the screen cannot disagree
  /// with it.
  final List<int> playableIndices;

  final UnoCard topCard;
  final UnoColour activeColour;

  final PlayerId currentPlayer;
  final bool yourTurn;

  /// True when you have drawn and must now play that card or pass.
  final bool hasDrawn;

  /// How many cards each player holds, you included.
  final Map<PlayerId, int> handCounts;

  final List<PlayerId> playerOrder;
  final int direction;
  final int drawPileCount;

  /// Who is sitting on one card without having said it. Public, because at a
  /// real table everybody can see the hand size and the catching is the fun.
  final List<PlayerId> catchable;

  /// Who has one card left and did say it.
  final List<PlayerId> saidUno;

  // --- Only populated once the round is over ---
  final PlayerId? winnerId;

  /// Points the winner collected, by whose hand they came out of.
  final Map<PlayerId, int>? handPoints;

  const UnoView({
    required this.phase,
    required this.yourHand,
    required this.playableIndices,
    required this.topCard,
    required this.activeColour,
    required this.currentPlayer,
    required this.yourTurn,
    required this.hasDrawn,
    required this.handCounts,
    required this.playerOrder,
    required this.direction,
    required this.drawPileCount,
    required this.catchable,
    required this.saidUno,
    this.winnerId,
    this.handPoints,
  });
}
