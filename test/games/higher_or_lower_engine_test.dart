import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/higher_or_lower/higher_or_lower_engine.dart';
import 'package:no_signal/games/higher_or_lower/higher_or_lower_state.dart';

const engine = HigherOrLowerEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 3, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

HigherOrLowerState _apply(
  HigherOrLowerState state,
  HigherOrLowerMove move,
) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(HigherOrLowerState state, HigherOrLowerMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// Force the deck into a specific arrangement, so a test can pick exactly the
/// current/next pair it needs instead of hunting for a seed that behaves.
HigherOrLowerState _withDeck(HigherOrLowerState state, List<Card> deck, {int? index}) =>
    HigherOrLowerState(
      playerOrder: state.playerOrder,
      deck: deck,
      index: index ?? state.index,
      correctGuesses: state.correctGuesses,
      turnIndex: state.turnIndex,
      seed: state.seed,
    );

Card _c(int rank, [Suit suit = Suit.spades]) => Card(rank: rank, suit: suit);

void main() {
  group('the deck at the start', () {
    test('is a full 52 cards, one of each rank/suit combination', () {
      final state = engine.createInitialState(_setup());
      expect(state.deck.length, 52);
      final unique = state.deck.map((c) => '${c.rank}-${c.suit}').toSet();
      expect(unique.length, 52);
    });

    test('the shuffle is deterministic from the seed', () {
      final a = engine.createInitialState(_setup(seed: 7)).deck;
      final b = engine.createInitialState(_setup(seed: 7)).deck;
      expect(a, b);
    });

    test('a different seed shuffles differently', () {
      final a = engine.createInitialState(_setup(seed: 7)).deck;
      final b = engine.createInitialState(_setup(seed: 8)).deck;
      expect(a, isNot(b));
    });

    test('play starts on the first card, first player, nobody scored yet', () {
      final state = engine.createInitialState(_setup());
      expect(state.index, 0);
      expect(state.currentPlayer, 'p0');
      for (final id in state.playerOrder) {
        expect(state.guessesOf(id), 0);
      }
    });

    test('refuses a table that is too small or too large', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 9)),
        throwsArgumentError,
      );
    });
  });

  group('guessing', () {
    late HigherOrLowerState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('a correct Higher guess scores a point', () {
      var state = _withDeck(base, [_c(5), _c(9), _c(2)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      expect(state.guessesOf('p0'), 1);
      expect(state.index, 1);
      expect(state.lastGuessCorrect, isTrue);
    });

    test('a correct Lower guess scores a point', () {
      var state = _withDeck(base, [_c(9), _c(3), _c(2)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.lower),
      );
      expect(state.guessesOf('p0'), 1);
      expect(state.lastGuessCorrect, isTrue);
    });

    test('an incorrect guess scores nothing', () {
      var state = _withDeck(base, [_c(5), _c(2), _c(9)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      expect(state.guessesOf('p0'), 0);
      expect(state.lastGuessCorrect, isFalse);
    });

    test('Ace is low: 2 beats Ace on a Higher guess', () {
      var state = _withDeck(base, [_c(1), _c(2), _c(9)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      expect(state.guessesOf('p0'), 1);
    });

    test('Ace is low: nothing is lower than an Ace', () {
      var state = _withDeck(base, [_c(1), _c(5), _c(9)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.lower),
      );
      expect(state.guessesOf('p0'), 0);
      expect(state.lastGuessCorrect, isFalse);
    });

    test('an exact-value tie scores nobody, whichever way they guessed', () {
      var higherState = _withDeck(base, [_c(7, Suit.spades), _c(7, Suit.hearts), _c(2)]);
      higherState = _apply(
        higherState,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      expect(higherState.guessesOf('p0'), 0);
      expect(higherState.lastGuessCorrect, isFalse);

      var lowerState = _withDeck(base, [_c(7, Suit.spades), _c(7, Suit.hearts), _c(2)]);
      lowerState = _apply(
        lowerState,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.lower),
      );
      expect(lowerState.guessesOf('p0'), 0);
      expect(lowerState.lastGuessCorrect, isFalse);
    });

    test('a tie still counts as a turn — play passes to the next player', () {
      var state = _withDeck(base, [_c(7), _c(7), _c(2)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      expect(state.currentPlayer, 'p1');
    });
  });

  group('turn order', () {
    late HigherOrLowerState base;
    setUp(() => base = engine.createInitialState(_setup(players: 3)));

    test('correct guess, next player: turn always advances on a guess', () {
      var state = _withDeck(base, [_c(5), _c(9), _c(2), _c(3)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      expect(state.currentPlayer, 'p1');
    });

    test('a wrong guess also passes the turn — no streaks', () {
      var state = _withDeck(base, [_c(9), _c(2), _c(5), _c(3)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      expect(state.currentPlayer, 'p1');
    });

    test('turn order wraps round the table', () {
      var state = _withDeck(base, [_c(5), _c(9), _c(2), _c(3)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p1', guess: Guess.lower),
      );
      expect(state.currentPlayer, 'p2');
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p2', guess: Guess.lower),
      );
      expect(state.currentPlayer, 'p0');
    });
  });

  group('the round ends when the deck runs out', () {
    test('the last card leaves no next card, and the round is finished', () {
      final base = engine.createInitialState(_setup(players: 2));
      final twoCardDeck = [_c(5), _c(9)];
      var state = _withDeck(base, twoCardDeck);

      expect(state.isFinished, isFalse);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );

      expect(state.isFinished, isTrue);
      expect(engine.isComplete(state), isTrue);
    });

    test('once finished, no more guesses are accepted', () {
      final base = engine.createInitialState(_setup(players: 2));
      var state = _withDeck(base, [_c(5), _c(9)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );

      expect(
        _rejection(
          state,
          const GuessHigherOrLower(playerId: 'p1', guess: Guess.higher),
        ),
        contains('deck is out'),
      );
    });

    test('a full 52-card round plays exactly 51 guesses', () {
      var state = engine.createInitialState(_setup(players: 3, seed: 99));
      var guesses = 0;

      while (!state.isFinished) {
        guesses++;
        state = _apply(
          state,
          GuessHigherOrLower(playerId: state.currentPlayer, guess: Guess.higher),
        );
        expect(guesses, lessThan(200), reason: 'round never finished');
      }

      expect(guesses, 51);
    });
  });

  group('illegal moves are refused, not thrown', () {
    late HigherOrLowerState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('guessing out of turn', () {
      expect(
        _rejection(
          base,
          const GuessHigherOrLower(playerId: 'p1', guess: Guess.higher),
        ),
        contains('Not your turn'),
      );
    });

    test('a rejected move changes nothing', () {
      engine.applyMove(
        base,
        const GuessHigherOrLower(playerId: 'p1', guess: Guess.higher),
      );
      expect(base.index, 0);
      expect(base.currentPlayer, 'p0');
    });
  });

  group('scoring', () {
    test('roundScores mirrors the correct-guess tally', () {
      var state = engine.createInitialState(_setup(players: 2));
      state = _withDeck(state, [_c(5), _c(9), _c(2)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p1', guess: Guess.lower),
      );

      final scores = engine.roundScores(state);
      expect(scores['p0'], 1);
      expect(scores['p1'], 1);
    });

    test('an unstarted round scores nobody anything', () {
      final state = engine.createInitialState(_setup());
      expect(engine.roundScores(state).values.every((v) => v == 0), isTrue);
    });
  });

  group('rule #4 — who may send what', () {
    test('a guess belongs to the player named in it', () {
      final base = engine.createInitialState(_setup());
      expect(
        engine.authorityOf(
          base,
          const GuessHigherOrLower(playerId: 'p1', guess: Guess.higher),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
    });
  });

  group('rule #3 — the view does not leak the next card', () {
    test('the view exposes the current card but never the one behind it', () {
      final base = engine.createInitialState(_setup());
      final state = _withDeck(base, [_c(5), _c(9), _c(2)]);

      final view = engine.viewFor(state, 'p0');
      expect(view.currentCard, _c(5));

      // The view type carries no field for the next card at all — the only
      // way to prove secrecy that cannot regress into a leaky field later.
      final json = engine.viewToJson(view);
      expect(json.containsKey('nextCard'), isFalse);
      // And the actual next-card rank must not appear anywhere on the wire.
      expect(json.toString().contains('"rank": 9'), isFalse);
    });

    test('after a guess, the newly revealed card becomes public', () {
      final base = engine.createInitialState(_setup());
      var state = _withDeck(base, [_c(5), _c(9), _c(2)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );

      final view = engine.viewFor(state, 'p1');
      expect(view.currentCard, _c(9));
      expect(view.lastRevealedCard, _c(9));
      expect(view.lastGuessCorrect, isTrue);
    });

    test('before any guess, lastRevealedCard is null', () {
      final state = engine.createInitialState(_setup());
      final view = engine.viewFor(state, 'p0');
      expect(view.lastRevealedCard, isNull);
    });

    test('cardsRemaining counts guesses still possible, not cards left physically', () {
      final base = engine.createInitialState(_setup(players: 2));
      final state = _withDeck(base, [_c(5), _c(9), _c(2)]);
      final view = engine.viewFor(state, 'p0');
      // 3 cards in the deck, 1 current, so 2 more guesses possible.
      expect(view.cardsRemaining, 2);
    });
  });

  group('the wire format', () {
    test('every move survives a round trip', () {
      for (final move in [
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
        const GuessHigherOrLower(playerId: 'p1', guess: Guess.lower),
      ]) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'flipTheTable'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip', () {
      final base = engine.createInitialState(_setup());
      var state = _withDeck(base, [_c(5), _c(9), _c(2)]);
      state = _apply(
        state,
        const GuessHigherOrLower(playerId: 'p0', guess: Guess.higher),
      );

      final view = engine.viewFor(state, 'p1');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.currentCard, view.currentCard);
      expect(back.currentPlayer, view.currentPlayer);
      expect(back.correctGuesses, view.correctGuesses);
      expect(back.lastRevealedCard, view.lastRevealedCard);
      expect(back.lastGuess, view.lastGuess);
      expect(back.lastGuessCorrect, view.lastGuessCorrect);
      expect(back.isFinished, view.isFinished);
    });
  });

  group('a whole round plays out', () {
    test('bots guess "higher" throughout until the deck is exhausted', () {
      var state = engine.createInitialState(_setup(players: 4, seed: 123));
      var guesses = 0;

      while (!state.isFinished) {
        guesses++;
        state = _apply(
          state,
          GuessHigherOrLower(playerId: state.currentPlayer, guess: Guess.higher),
        );
        expect(guesses, lessThan(200), reason: 'round never finished');
      }

      expect(state.isFinished, isTrue);
      expect(engine.isComplete(state), isTrue);
      final totalScored = state.playerOrder
          .map(state.guessesOf)
          .fold(0, (a, b) => a + b);
      expect(totalScored, greaterThan(0));
      expect(totalScored, lessThanOrEqualTo(51));
    });
  });
}
