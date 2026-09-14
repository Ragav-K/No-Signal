import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/taboo_cards.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/taboo/taboo_engine.dart';
import 'package:no_signal/games/taboo/taboo_state.dart';

const engine = TabooEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

TabooState _apply(TabooState s, TabooMove m) {
  final outcome = engine.applyMove(s, m);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

TabooState _active(TabooState s) => _apply(s, const StartTurn());

void main() {
  group('dealing', () {
    test('rejects too few or too many players', () {
      expect(
        () => engine.createInitialState(_setup(players: 3)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 4)),
        returnsNormally,
      );
      expect(
        () => engine.createInitialState(_setup(players: 12)),
        returnsNormally,
      );
      expect(
        () => engine.createInitialState(_setup(players: 13)),
        throwsArgumentError,
      );
    });

    test('splits players onto teams by alternating seat order', () {
      final s = engine.createInitialState(_setup(players: 6));

      expect(s.teamA, ['p0', 'p2', 'p4']);
      expect(s.teamB, ['p1', 'p3', 'p5']);
    });

    test('teams stay within one player of each other for odd counts', () {
      final s = engine.createInitialState(_setup(players: 5));

      expect((s.teamA.length - s.teamB.length).abs(), lessThanOrEqualTo(1));
    });

    test('deals a card from the bank, team A goes first, phase is ready', () {
      final s = engine.createInitialState(_setup());

      expect(kTabooCards.map((c) => c.word), contains(s.currentCard.word));
      expect(s.currentTeam, TabooTeam.a);
      expect(s.phase, TabooPhase.ready);
      expect(s.scoreA, 0);
      expect(s.scoreB, 0);
      expect(s.calls, isEmpty);
    });

    test('the same seed deals the same game', () {
      final a = engine.createInitialState(_setup(seed: 8));
      final b = engine.createInitialState(_setup(seed: 8));

      expect(a.currentCard.word, b.currentCard.word);
      expect(a.teamA, b.teamA);
    });
  });

  group('illegal moves', () {
    test('correct/skip/timeExpired are refused before the turn starts', () {
      final fresh = engine.createInitialState(_setup());

      expect(
        engine.applyMove(fresh, const MarkCorrect()),
        isA<MoveRejected<TabooState>>(),
      );
      expect(
        engine.applyMove(fresh, const MarkSkip()),
        isA<MoveRejected<TabooState>>(),
      );
      expect(
        engine.applyMove(fresh, const TimeExpired()),
        isA<MoveRejected<TabooState>>(),
      );
    });

    test('starting a turn twice is refused', () {
      final s = _active(engine.createInitialState(_setup()));

      expect(
        engine.applyMove(s, const StartTurn()),
        isA<MoveRejected<TabooState>>(),
      );
    });

    test('moves are refused once the game is over', () {
      var s = _active(engine.createInitialState(_setup()));
      // Force team A to the target so one TimeExpired ends the game.
      for (var i = 0; i < TabooState.kTargetScore; i++) {
        s = _apply(s, const MarkCorrect());
      }
      s = _apply(s, const TimeExpired());

      expect(s.phase, TabooPhase.gameOver);
      expect(
        engine.applyMove(s, const StartTurn()),
        isA<MoveRejected<TabooState>>(),
      );
      expect(
        engine.applyMove(s, const MarkCorrect()),
        isA<MoveRejected<TabooState>>(),
      );
      expect(
        engine.applyMove(s, const TimeExpired()),
        isA<MoveRejected<TabooState>>(),
      );
    });
  });

  group('scoring a turn', () {
    test('a correct call scores the clue-giving team and moves the card', () {
      var s = _active(engine.createInitialState(_setup()));
      final first = s.currentCard.word;

      s = _apply(s, const MarkCorrect());

      expect(s.calls.single.word, first);
      expect(s.calls.single.correct, isTrue);
      expect(s.calls.single.team, TabooTeam.a);
      expect(s.currentCard.word, isNot(first));
      expect(s.scoreA, 1);
      expect(s.scoreB, 0);
    });

    test('a skip scores nothing and still moves the card — no penalty', () {
      var s = _active(engine.createInitialState(_setup()));
      final first = s.currentCard.word;

      s = _apply(s, const MarkSkip());

      expect(s.calls.single.word, first);
      expect(s.calls.single.correct, isFalse);
      expect(s.scoreA, 0);
      expect(s.scoreB, 0);
    });

    test('an exhausted deck reshuffles rather than stalling', () {
      var s = _active(engine.createInitialState(_setup()));

      for (var i = 0; i < kTabooCards.length + 10; i++) {
        s = _apply(s, const MarkCorrect());
        expect(s.currentCard.word, isNotEmpty);
      }
      expect(s.calls.length, kTabooCards.length + 10);
    });
  });

  group('turn rotation', () {
    test('TimeExpired hands the phone to the other team', () {
      var s = _active(engine.createInitialState(_setup(players: 4)));
      expect(s.currentTeam, TabooTeam.a);

      s = _apply(s, const TimeExpired());

      expect(s.currentTeam, TabooTeam.b);
      expect(s.phase, TabooPhase.ready);
    });

    test('the clue-giver rotates within a team across that team\'s turns', () {
      var s = engine.createInitialState(_setup(players: 4));
      // teamA = [p0, p2], teamB = [p1, p3]
      expect(s.clueGiverId, 'p0');

      s = _apply(_active(s), const TimeExpired()); // A's turn done -> B
      expect(s.clueGiverId, 'p1');

      s = _apply(_active(s), const TimeExpired()); // B's turn done -> A
      expect(s.clueGiverId, 'p2'); // A's second player

      s = _apply(_active(s), const TimeExpired()); // A done -> B
      expect(s.clueGiverId, 'p3'); // B's second player

      s = _apply(_active(s), const TimeExpired()); // B done -> A
      expect(s.clueGiverId, 'p0'); // wraps back to A's first player
    });
  });

  group('game end', () {
    test('reaching the target score ends the game for that team', () {
      var s = engine.createInitialState(_setup());
      s = _active(s);
      for (var i = 0; i < TabooState.kTargetScore; i++) {
        s = _apply(s, const MarkCorrect());
      }
      expect(s.scoreA, TabooState.kTargetScore);
      expect(s.phase, TabooPhase.active);

      s = _apply(s, const TimeExpired());

      expect(s.phase, TabooPhase.gameOver);
      expect(s.winner, TabooTeam.a);
    });

    test('falling short of the target keeps the game going', () {
      var s = _active(engine.createInitialState(_setup()));
      s = _apply(s, const MarkCorrect());
      s = _apply(s, const TimeExpired());

      expect(s.phase, TabooPhase.ready);
      expect(s.winner, isNull);
    });
  });

  group('round scores', () {
    test('every player on the winning team gets the flat winner points', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _active(s);
      for (var i = 0; i < TabooState.kTargetScore; i++) {
        s = _apply(s, const MarkCorrect());
      }
      s = _apply(s, const TimeExpired());

      expect(s.winner, TabooTeam.a);
      expect(engine.roundScores(s), {
        'p0': TabooEngine.kWinnerPoints,
        'p2': TabooEngine.kWinnerPoints,
      });
    });

    test('no scores until the game is over', () {
      var s = _active(engine.createInitialState(_setup()));
      s = _apply(s, const MarkCorrect());
      expect(engine.roundScores(s), isEmpty);
    });
  });

  group('views', () {
    test('only the clue-giver sees the card', () {
      final s = engine.createInitialState(_setup(players: 4));

      final giverView = engine.viewFor(s, s.clueGiverId);
      expect(giverView.card, isNotNull);
      expect(giverView.card!.word, s.currentCard.word);
      expect(giverView.youAreClueGiver, isTrue);

      for (final id in s.playerOrder.where((id) => id != s.clueGiverId)) {
        final view = engine.viewFor(s, id);
        expect(view.card, isNull);
        expect(view.youAreClueGiver, isFalse);
      }
    });

    test('calls and winner appear only once the game is over', () {
      var s = _active(engine.createInitialState(_setup()));
      s = _apply(s, const MarkCorrect());

      final mid = engine.viewFor(s, s.clueGiverId);
      expect(mid.calls, isNull);
      expect(mid.winner, isNull);

      for (var i = 0; i < TabooState.kTargetScore - 1; i++) {
        s = _apply(s, const MarkCorrect());
      }
      s = _apply(s, const TimeExpired());

      final over = engine.viewFor(s, 'p0');
      expect(over.calls, isNotNull);
      expect(over.winner, TabooTeam.a);
    });
  });

  group('purity and serialisation', () {
    test('applyMove does not mutate what it was given', () {
      final s = _active(engine.createInitialState(_setup()));
      engine.applyMove(s, const MarkCorrect());

      expect(s.calls, isEmpty);
    });

    test('moves survive a JSON round trip', () {
      for (final m in <TabooMove>[
        const StartTurn(),
        const MarkCorrect(),
        const MarkSkip(),
        const TimeExpired(),
      ]) {
        expect(
          engine.moveToJson(engine.moveFromJson(engine.moveToJson(m))),
          engine.moveToJson(m),
        );
      }
      expect(
        () => engine.moveFromJson({'type': 'nonsense'}),
        throwsArgumentError,
      );
    });

    test('a view with a card round-trips', () {
      final s = engine.createInitialState(_setup());
      final view = engine.viewFor(s, s.clueGiverId);
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.card!.word, view.card!.word);
      expect(back.card!.tabooWords, view.card!.tabooWords);
      expect(back.youAreClueGiver, isTrue);
    });

    test('a game-over view round-trips with its calls', () {
      var s = _active(engine.createInitialState(_setup()));
      for (var i = 0; i < TabooState.kTargetScore; i++) {
        s = _apply(s, const MarkCorrect());
      }
      s = _apply(s, const TimeExpired());

      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.winner, TabooTeam.a);
      expect(back.calls, hasLength(TabooState.kTargetScore));
    });
  });
}
