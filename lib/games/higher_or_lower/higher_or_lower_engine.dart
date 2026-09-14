// PURE DART. No Flutter imports.
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'higher_or_lower_state.dart';

/// The rules of Higher or Lower.
///
/// House rules, written down so nobody argues at the table:
///
///  * **One deck, shuffled once.** A standard 52-card deck is shuffled at the
///    start of the round from [GameSetup.seed] — see [shuffledDeck] — and
///    played straight through, card by card. Nothing is reshuffled mid-round.
///  * **Ace is low.** Rank 1, directly below the 2, no wraparound. See the
///    doc on [Card] for why: it keeps every comparison a plain integer
///    subtraction and makes the two ends of the deck genuinely the two ends.
///  * **Correct guess, next player's turn.** No streaks. This is the calmer
///    pacing choice on purpose — everybody gets a roughly even number of
///    guesses over the course of a round (51 guesses across the group, so
///    with `n` players everybody gets at least `51 ~/ n` turns), rather than
///    one lucky or careful player hogging the deck. It also means a single
///    wrong guess never costs a player their whole turn queue — they were
///    only ever getting one guess anyway.
///  * **A tie is nobody's fault and nobody's point.** If the next card is the
///    *same rank* as the current card, that is neither higher nor lower than
///    guessed, so no guess could have been "correct". It scores no point,
///    same as any other wrong guess — but it also is not evidence of a bad
///    guess. It counts as this player's turn regardless (the turn still
///    passes, per the rule above), because the deck must advance and someone
///    has to have gone.
///  * **Sudden death for nobody.** The round is not eliminating — everybody
///    keeps guessing on their turns until the deck runs out. Fifty-one
///    guesses across the whole table (fifty-two cards, the first one only
///    ever the opener), and whoever has the most correct at the end wins the
///    round.
class HigherOrLowerEngine
    implements
        GameEngine<HigherOrLowerState, HigherOrLowerMove, HigherOrLowerView> {
  const HigherOrLowerEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 8;

  @override
  HigherOrLowerState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Higher or Lower needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Higher or Lower takes at most $maxPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();
    final deck = shuffledDeck(setup.seed);

    return HigherOrLowerState(
      playerOrder: order,
      deck: deck,
      index: 0,
      correctGuesses: {for (final id in order) id: 0},
      turnIndex: 0,
      seed: setup.seed,
    );
  }

  @override
  MoveOutcome<HigherOrLowerState> applyMove(
    HigherOrLowerState state,
    HigherOrLowerMove move,
  ) => switch (move) {
    GuessHigherOrLower() => _guess(state, move),
  };

  MoveOutcome<HigherOrLowerState> _guess(
    HigherOrLowerState state,
    GuessHigherOrLower move,
  ) {
    if (state.isFinished) return const MoveRejected('The deck is out');
    if (move.playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }

    final current = state.currentCard;
    final next = state.nextCard;
    if (next == null) {
      // Guarded by isFinished above, but kept explicit rather than a null
      // assertion — a clearer message if this branch is ever reachable.
      return const MoveRejected('The deck is out');
    }

    // Exact-value match: the next card ties the current one in rank. Neither
    // "higher" nor "lower" could have been right, so no guess scores here —
    // see the class doc for why this is not a punishment, just a wash.
    final tie = next.rank == current.rank;
    final correct =
        !tie &&
        (move.guess == Guess.higher
            ? next.rank > current.rank
            : next.rank < current.rank);

    final tallies = {...state.correctGuesses};
    if (correct) tallies[move.playerId] = (tallies[move.playerId] ?? 0) + 1;

    return MoveAccepted(
      state.copyWith(
        index: state.index + 1,
        correctGuesses: tallies,
        // Correct guess, next player's turn — and a tie or a wrong guess
        // passes the turn too, since a guess was still spent either way.
        turnIndex: (state.turnIndex + 1) % state.playerOrder.length,
        lastGuess: move.guess,
        lastGuessCorrect: correct,
      ),
    );
  }

  @override
  HigherOrLowerView viewFor(HigherOrLowerState state, PlayerId viewer) =>
      HigherOrLowerView(
        playerOrder: List.unmodifiable(state.playerOrder),
        currentPlayer: state.currentPlayer,
        yourTurn: viewer == state.currentPlayer,
        currentCard: state.currentCard,
        // Cards left to be revealed, i.e. guesses still possible.
        cardsRemaining: state.deck.length - 1 - state.index,
        correctGuesses: Map.unmodifiable(state.correctGuesses),
        isFinished: state.isFinished,
        // The card just revealed by the last guess is public; the one still
        // waiting behind it (state.nextCard) is deliberately never surfaced
        // here — that is the one secret this engine keeps.
        lastRevealedCard: state.index > 0 ? state.deck[state.index] : null,
        lastGuess: state.lastGuess,
        lastGuessCorrect: state.lastGuessCorrect,
      );

  @override
  bool isComplete(HigherOrLowerState state) => state.isFinished;

  /// The game's natural score — correct guesses — doubles as the round
  /// score, the same shape as a game where score is literally box count.
  @override
  Map<PlayerId, int> roundScores(HigherOrLowerState state) => {
    for (final id in state.playerOrder) id: state.guessesOf(id),
  };

  /// A guess belongs to whoever is named in it — nobody may guess on
  /// somebody else's turn.
  @override
  MoveAuthority authorityOf(HigherOrLowerState state, HigherOrLowerMove move) =>
      switch (move) {
        GuessHigherOrLower(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format ---------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(HigherOrLowerMove move) => switch (move) {
    GuessHigherOrLower(:final playerId, :final guess) => {
      'type': 'guess',
      'playerId': playerId,
      'guess': guess.name,
    },
  };

  @override
  HigherOrLowerMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'guess' => GuessHigherOrLower(
          playerId: json['playerId']! as PlayerId,
          guess: Guess.values.byName(json['guess']! as String),
        ),
        final unknown =>
          throw ArgumentError('Unknown Higher or Lower move type: $unknown'),
      };

  @override
  Map<String, Object?> viewToJson(HigherOrLowerView view) => {
    'playerOrder': view.playerOrder,
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'currentCard': view.currentCard.toJson(),
    'cardsRemaining': view.cardsRemaining,
    'correctGuesses': view.correctGuesses,
    'isFinished': view.isFinished,
    'lastRevealedCard': view.lastRevealedCard?.toJson(),
    'lastGuess': view.lastGuess?.name,
    'lastGuessCorrect': view.lastGuessCorrect,
  };

  @override
  HigherOrLowerView viewFromJson(Map<String, Object?> json) =>
      HigherOrLowerView(
        playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
        currentPlayer: json['currentPlayer']! as PlayerId,
        yourTurn: json['yourTurn']! as bool,
        currentCard: Card.fromJson(
          (json['currentCard']! as Map).cast<String, Object?>(),
        ),
        cardsRemaining: json['cardsRemaining']! as int,
        correctGuesses: (json['correctGuesses']! as Map).cast<PlayerId, int>(),
        isFinished: json['isFinished']! as bool,
        lastRevealedCard: json['lastRevealedCard'] == null
            ? null
            : Card.fromJson(
                (json['lastRevealedCard']! as Map).cast<String, Object?>(),
              ),
        lastGuess: json['lastGuess'] == null
            ? null
            : Guess.values.byName(json['lastGuess']! as String),
        lastGuessCorrect: json['lastGuessCorrect'] as bool?,
      );
}
