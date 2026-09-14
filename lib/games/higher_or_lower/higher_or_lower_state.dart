// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/player.dart';

/// The four suits. Cosmetic only — rank is all the rules care about.
enum Suit { clubs, diamonds, hearts, spades }

extension SuitInfo on Suit {
  String get symbol => switch (this) {
    Suit.clubs => '♣',
    Suit.diamonds => '♦',
    Suit.hearts => '♥',
    Suit.spades => '♠',
  };

  /// Hearts and diamonds are drawn red, the other two black.
  bool get isRed => this == Suit.hearts || this == Suit.diamonds;
}

/// One playing card.
///
/// House rule, written down so nobody argues at the table: **the Ace is low**,
/// worth 1, sitting directly below the 2. There is no wraparound — an Ace
/// never counts as "higher than a King" the way it can in some card games.
/// That keeps the comparison a single integer subtraction with no special
/// case, and it means the two ends of the deck (Ace and King) are genuinely
/// the two ends: nothing beats a King, nothing loses to an Ace.
class Card {
  /// 1 (Ace) through 13 (King).
  final int rank;
  final Suit suit;

  const Card({required this.rank, required this.suit});

  static const _names = {
    1: 'A',
    11: 'J',
    12: 'Q',
    13: 'K',
  };

  /// "A", "2".."10", "J", "Q", "K" — how a rank is said out loud.
  String get rankLabel => _names[rank] ?? '$rank';

  String get label => '$rankLabel${suit.symbol}';

  Map<String, Object?> toJson() => {'rank': rank, 'suit': suit.name};

  factory Card.fromJson(Map<String, Object?> json) => Card(
    rank: json['rank']! as int,
    suit: Suit.values.byName(json['suit']! as String),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Card && other.rank == rank && other.suit == suit);

  @override
  int get hashCode => Object.hash(rank, suit);

  @override
  String toString() => 'Card($label)';
}

/// A full 52-card deck in a fixed, unshuffled order — the order [shuffledDeck]
/// starts from before applying the seeded riffle.
List<Card> _freshDeck() => [
  for (final suit in Suit.values)
    for (var rank = 1; rank <= 13; rank++) Card(rank: rank, suit: suit),
];

/// The deck for a round, shuffled once and deterministically from [seed].
///
/// Same technique as Ludo's dice: a `Random(seed)` rather than a bare
/// `Random()`, so the same seed always deals the same 52 cards in the same
/// order. That makes a round replayable and means a client cannot claim the
/// deck came out differently from how the host dealt it.
List<Card> shuffledDeck(int seed) {
  final deck = _freshDeck();
  deck.shuffle(Random(seed));
  return List.unmodifiable(deck);
}

/// A guess about the next card.
enum Guess { higher, lower }

/// Everything a player can do: guess whether the next card beats the current
/// one.
sealed class HigherOrLowerMove {
  const HigherOrLowerMove();
}

final class GuessHigherOrLower extends HigherOrLowerMove {
  final PlayerId playerId;
  final Guess guess;
  const GuessHigherOrLower({required this.playerId, required this.guess});
}

/// The state of one round.
///
/// The deck itself — [_deck] — is the one thing that has to stay secret from
/// the UI until it is revealed. [index] points at the card currently face up;
/// the card at `index + 1` is the next card, known to the engine the moment
/// the deck is shuffled, but it must not leak out through [viewFor] before a
/// guess resolves it. Everything else (whose turn, the tallies, the revealed
/// cards so far) is public the instant it happens, same as a face-up board
/// game — there is no hand to hide, only a deck to keep face down.
class HigherOrLowerState {
  final List<PlayerId> playerOrder;
  final List<Card> deck;

  /// Index of the currently revealed ("face up") card.
  final int index;

  final Map<PlayerId, int> correctGuesses;
  final int turnIndex;
  final int seed;

  /// Set the moment a guess is resolved, so the screen can show
  /// "Correct!" / "Wrong — it was a 4" for a beat before moving on. Cleared
  /// on the next guess.
  final bool? lastGuessCorrect;
  final Guess? lastGuess;

  const HigherOrLowerState({
    required this.playerOrder,
    required this.deck,
    required this.index,
    required this.correctGuesses,
    required this.turnIndex,
    required this.seed,
    this.lastGuessCorrect,
    this.lastGuess,
  });

  HigherOrLowerState copyWith({
    int? index,
    Map<PlayerId, int>? correctGuesses,
    int? turnIndex,
    bool? lastGuessCorrect,
    Guess? lastGuess,
  }) => HigherOrLowerState(
    playerOrder: playerOrder,
    deck: deck,
    index: index ?? this.index,
    correctGuesses: correctGuesses ?? this.correctGuesses,
    turnIndex: turnIndex ?? this.turnIndex,
    seed: seed,
    lastGuessCorrect: lastGuessCorrect,
    lastGuess: lastGuess,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  Card get currentCard => deck[index];

  /// The card that would be revealed by the next guess, or null if the deck
  /// is exhausted (the current card is the last one). Kept off the wire until
  /// a guess resolves it — see [HigherOrLowerState] doc.
  Card? get nextCard => index + 1 < deck.length ? deck[index + 1] : null;

  /// Fifty-one guesses possible across a 52-card deck: the round ends once
  /// there is no next card left to compare against.
  bool get isFinished => nextCard == null;

  int guessesOf(PlayerId id) => correctGuesses[id] ?? 0;
}

/// What one player is allowed to know.
///
/// A Higher or Lower table is face up in every respect except one: the next
/// card. [nextCard] is deliberately absent here — the only things this view
/// carries about "what's coming" are the outcome of a guess already made
/// ([lastRevealedCard]) and how many cards remain ([cardsRemaining]), neither
/// of which tells you what rank is about to turn up.
class HigherOrLowerView {
  final List<PlayerId> playerOrder;
  final PlayerId currentPlayer;
  final bool yourTurn;

  final Card currentCard;

  /// How many more guesses are possible before the deck runs out.
  final int cardsRemaining;

  final Map<PlayerId, int> correctGuesses;

  /// The card just revealed by the last guess, or null before the first
  /// guess of the round. Public the instant it happens — it is the old
  /// "current card" by the time anyone reads this.
  final Card? lastRevealedCard;
  final Guess? lastGuess;
  final bool? lastGuessCorrect;

  final bool isFinished;

  const HigherOrLowerView({
    required this.playerOrder,
    required this.currentPlayer,
    required this.yourTurn,
    required this.currentCard,
    required this.cardsRemaining,
    required this.correctGuesses,
    required this.isFinished,
    this.lastRevealedCard,
    this.lastGuess,
    this.lastGuessCorrect,
  });
}
