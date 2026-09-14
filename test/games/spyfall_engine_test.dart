import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/spyfall/spyfall_engine.dart';
import 'package:no_signal/content/spy_locations.dart';
import 'package:no_signal/games/spyfall/spyfall_state.dart';

const engine = SpyfallEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 5, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

SpyfallState _apply(SpyfallState state, SpyfallMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

SpyfallState _toVoting(SpyfallState state) {
  var s = state;
  for (final id in s.playerOrder) {
    s = _apply(s, MarkRevealed(id));
  }
  return _apply(s, const StartVoting());
}

/// Finds a deal where a specific player is the spy, so outcomes are testable.
SpyfallState _dealWithSpy(String wanted, {int players = 4}) {
  for (var seed = 0; seed < 500; seed++) {
    final s = engine.createInitialState(_setup(players: players, seed: seed));
    if (s.spyId == wanted) return s;
  }
  fail('no seed produced $wanted as spy');
}

/// Everyone votes for [target].
SpyfallState _allVoteFor(SpyfallState state, String target) {
  var s = state;
  for (final id in s.playerOrder) {
    if (id == target) {
      // The accused has to vote for somebody else.
      s = _apply(
        s,
        CastVote(
          voterId: id,
          accusedId: s.playerOrder.firstWhere((o) => o != id),
        ),
      );
    } else {
      s = _apply(s, CastVote(voterId: id, accusedId: target));
    }
  }
  return s;
}

void main() {
  group('dealing', () {
    test('needs at least four players', () {
      expect(
        () => engine.createInitialState(_setup(players: 3)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 4)),
        returnsNormally,
      );
    });

    test('the spy gets no location and no role', () {
      final s = engine.createInitialState(_setup());

      expect(s.locationFor(s.spyId), isNull);
      expect(s.roleFor(s.spyId), isNull);
      expect(s.roles.containsKey(s.spyId), isFalse);
    });

    test('everyone else shares the location and has a role', () {
      final s = engine.createInitialState(_setup(players: 6));

      for (final id in s.playerOrder.where((id) => id != s.spyId)) {
        expect(s.locationFor(id), s.location);
        expect(s.roleFor(id), isNotNull);
        expect(s.roleFor(id), isNotEmpty);
      }
    });

    test('the location is a real one from the bank', () {
      for (var seed = 0; seed < 30; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(kAllSpyLocationNames, contains(s.location));
      }
    });

    test('roles come from that location, not another', () {
      for (var seed = 0; seed < 30; seed++) {
        final s = engine.createInitialState(_setup(players: 5, seed: seed));
        final location = kSpyLocations.firstWhere((l) => l.name == s.location);

        for (final role in s.roles.values) {
          expect(location.roles, contains(role));
        }
      }
    });

    test('roles are distinct while the list is long enough', () {
      final s = engine.createInitialState(_setup(players: 5, seed: 11));
      // 5 players = 4 non-spies, and every location has 7 roles.
      expect(s.roles.values.toSet().length, s.roles.length);
    });

    test('a group larger than the role list still deals without crashing', () {
      // Locations have 7 roles; 12 players means 11 non-spies.
      final s = engine.createInitialState(_setup(players: 12, seed: 5));

      expect(s.roles.length, 11);
      for (final id in s.playerOrder.where((id) => id != s.spyId)) {
        expect(s.roleFor(id), isNotNull);
      }
    });

    test('the same seed deals an identical round', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));

      expect(a.spyId, b.spyId);
      expect(a.location, b.location);
      expect(a.roles, b.roles);
      expect(a.firstQuestionerIndex, b.firstQuestionerIndex);
    });

    test('the spy moves around between deals', () {
      final spies = {
        for (var seed = 0; seed < 60; seed++)
          engine.createInitialState(_setup(players: 5, seed: seed)).spyId,
      };
      expect(spies.length, 5);
    });

    test('the first questioner is not fixed', () {
      final first = {
        for (var seed = 0; seed < 60; seed++)
          engine
              .createInitialState(_setup(players: 5, seed: seed))
              .questionOrder
              .first,
      };
      expect(first.length, greaterThan(1));
    });

    test('the board is a readable subset, not the whole bank', () {
      final s = engine.createInitialState(_setup());

      expect(s.locationBoard, hasLength(kSpyBoardSize));
      expect(
        kSpyLocations.length,
        greaterThan(kSpyBoardSize),
        reason: 'a subset is only meaningful if the bank is bigger',
      );
      for (final name in s.locationBoard) {
        expect(kAllSpyLocationNames, contains(name));
      }
    });

    test('the board always contains the true location', () {
      // Without this the spy could be unable to guess correctly at all.
      for (var seed = 0; seed < 80; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(s.locationBoard, contains(s.location));
      }
    });

    test('the board has no duplicates', () {
      for (var seed = 0; seed < 40; seed++) {
        final s = engine.createInitialState(_setup(seed: seed));
        expect(s.locationBoard.toSet(), hasLength(kSpyBoardSize));
      }
    });

    test('the board varies between rounds', () {
      final boards = {
        for (var seed = 0; seed < 20; seed++)
          engine.createInitialState(_setup(seed: seed)).locationBoard.join('|'),
      };
      expect(boards.length, greaterThan(1));
    });

    test('the board is part of the reproducible deal', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));
      expect(a.locationBoard, b.locationBoard);
    });
  });

  group('phase flow', () {
    test('reveal advances only when everyone has looked', () {
      var s = engine.createInitialState(_setup(players: 4));

      s = _apply(s, const MarkRevealed('p0'));
      s = _apply(s, const MarkRevealed('p1'));
      s = _apply(s, const MarkRevealed('p2'));
      expect(s.phase, SpyfallPhase.reveal);

      s = _apply(s, const MarkRevealed('p3'));
      expect(s.phase, SpyfallPhase.question);
    });

    test('question -> vote', () {
      var s = engine.createInitialState(_setup(players: 4));
      for (final id in s.playerOrder) {
        s = _apply(s, MarkRevealed(id));
      }
      s = _apply(s, const StartVoting());
      expect(s.phase, SpyfallPhase.vote);
    });

    test('phase-jumping moves are rejected', () {
      final fresh = engine.createInitialState(_setup());

      expect(
        engine.applyMove(fresh, const StartVoting()),
        isA<MoveRejected<SpyfallState>>(),
      );
      expect(
        engine.applyMove(fresh, const SubmitSpyGuess('Airport')),
        isA<MoveRejected<SpyfallState>>(),
      );
      expect(
        engine.applyMove(fresh, const CastVote(voterId: 'p0', accusedId: 'p1')),
        isA<MoveRejected<SpyfallState>>(),
      );
    });

    test('duplicate reveals and self-votes are rejected', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _apply(s, const MarkRevealed('p0'));
      expect(
        engine.applyMove(s, const MarkRevealed('p0')),
        isA<MoveRejected<SpyfallState>>(),
      );

      final voting = _toVoting(engine.createInitialState(_setup(players: 4)));
      expect(
        engine.applyMove(
          voting,
          const CastVote(voterId: 'p0', accusedId: 'p0'),
        ),
        isA<MoveRejected<SpyfallState>>(),
      );
    });
  });

  group('catching the spy leads to a guess', () {
    test('voting out the spy opens the spyGuess phase, not the result', () {
      final s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p2');

      expect(s.spyWasVotedOut, isTrue);
      expect(s.phase, SpyfallPhase.spyGuess);
      expect(engine.isComplete(s), isFalse);
    });

    test('voting out an innocent ends the round immediately', () {
      final s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p1');

      expect(s.spyWasVotedOut, isFalse);
      expect(s.phase, SpyfallPhase.result);
    });

    test('a tie ends the round and the spy survives', () {
      var s = _toVoting(_dealWithSpy('p2'));
      s = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p1', accusedId: 'p0'));
      s = _apply(s, const CastVote(voterId: 'p2', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p3', accusedId: 'p0'));

      expect(s.votedOut, isNull);
      expect(s.phase, SpyfallPhase.result);
      expect(s.spyWins, isTrue);
    });

    test('a correct guess snatches the win back', () {
      var s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p2');
      s = _apply(s, SubmitSpyGuess(s.location));

      expect(s.phase, SpyfallPhase.result);
      expect(s.spyGuessedCorrectly, isTrue);
      expect(s.spyWins, isTrue);
    });

    test('a wrong guess loses it', () {
      var s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p2');
      final wrong = s.locationBoard.firstWhere((l) => l != s.location);
      s = _apply(s, SubmitSpyGuess(wrong));

      expect(s.spyGuessedCorrectly, isFalse);
      expect(s.spyWins, isFalse);
    });

    test('a guess that is not on the board is rejected', () {
      final s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p2');

      expect(
        engine.applyMove(s, const SubmitSpyGuess('Ragavs bedroom')),
        isA<MoveRejected<SpyfallState>>(),
      );

      // A real location that simply isn't on this round's board is equally
      // invalid — the board, not the bank, is what the spy may choose from.
      final offBoard = kAllSpyLocationNames.firstWhere(
        (n) => !s.locationBoard.contains(n),
      );
      expect(
        engine.applyMove(s, SubmitSpyGuess(offBoard)),
        isA<MoveRejected<SpyfallState>>(),
      );
      expect(s.phase, SpyfallPhase.spyGuess, reason: 'state unchanged');
    });
  });

  group('scoring', () {
    test('no score before the round is over', () {
      expect(engine.roundScores(_toVoting(_dealWithSpy('p2'))), isEmpty);
    });

    test('spy caught and guesses wrong: the table scores', () {
      var s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p2');
      s = _apply(
        s,
        SubmitSpyGuess(s.locationBoard.firstWhere((l) => l != s.location)),
      );

      expect(engine.roundScores(s), {
        'p0': SpyfallEngine.kTableWin,
        'p1': SpyfallEngine.kTableWin,
        'p3': SpyfallEngine.kTableWin,
      });
    });

    test('spy caught but guesses right: the spy scores', () {
      var s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p2');
      s = _apply(s, SubmitSpyGuess(s.location));

      expect(engine.roundScores(s), {'p2': SpyfallEngine.kSpyWin});
    });

    test('spy never caught: the spy scores', () {
      final s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p1');
      expect(engine.roundScores(s), {'p2': SpyfallEngine.kSpyWin});
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('the spy is handed no location and no role', () {
      final s = engine.createInitialState(_setup(players: 5));
      final view = engine.viewFor(s, s.spyId);

      expect(view.youAreTheSpy, isTrue);
      expect(view.yourLocation, isNull);
      expect(view.yourRole, isNull);
    });

    test('a non-spy is never told who the spy is', () {
      final dealt = engine.createInitialState(_setup(players: 5));

      for (final s in [dealt, _toVoting(dealt)]) {
        for (final id in s.playerOrder) {
          final view = engine.viewFor(s, id);
          expect(view.spyId, isNull);
          expect(view.actualLocation, isNull);
          expect(view.spyWins, isNull);
        }
      }
    });

    test('a non-spy view carries their own location and role only', () {
      final s = engine.createInitialState(_setup(players: 5));

      for (final id in s.playerOrder.where((id) => id != s.spyId)) {
        final view = engine.viewFor(s, id);
        expect(view.youAreTheSpy, isFalse);
        expect(view.yourLocation, s.location);
        expect(view.yourRole, s.roleFor(id));
      }
    });

    test('the location board is visible to everyone including the spy', () {
      final s = engine.createInitialState(_setup(players: 5));

      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).locationBoard, s.locationBoard);
      }
    });

    test('the result view tells everyone the same story', () {
      var s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p2');
      s = _apply(s, SubmitSpyGuess(s.location));

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.spyId, s.spyId);
        expect(view.actualLocation, s.location);
        expect(view.spyGuess, s.spyGuess);
        expect(view.spyWins, s.spyWins);
        expect(view.voteTally, s.voteTally);
      }
    });
  });

  group('purity', () {
    test('applyMove does not mutate the state it was given', () {
      final original = engine.createInitialState(_setup(players: 4));

      engine.applyMove(original, const MarkRevealed('p0'));

      expect(original.revealed, isEmpty);
      expect(original.phase, SpyfallPhase.reveal);
    });

    test('a rejected move changes nothing', () {
      final s = engine.createInitialState(_setup(players: 4));
      final outcome = engine.applyMove(s, const MarkRevealed('ghost'));

      expect(outcome, isA<MoveRejected<SpyfallState>>());
      expect(s.revealed, isEmpty);
    });
  });

  group('serialisation (needed in Step 8)', () {
    test('moves survive a JSON round trip', () {
      final moves = <SpyfallMove>[
        const MarkRevealed('p2'),
        const StartVoting(),
        const CastVote(voterId: 'p1', accusedId: 'p3'),
        const SubmitSpyGuess('Airport'),
      ];

      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(back.runtimeType, move.runtimeType);
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is rejected loudly', () {
      expect(
        () => engine.moveFromJson({'type': 'nonsense'}),
        throwsArgumentError,
      );
    });

    test('a spy view round-trips with its nulls intact', () {
      final s = engine.createInitialState(_setup(players: 5));
      final view = engine.viewFor(s, s.spyId);
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.youAreTheSpy, isTrue);
      expect(back.yourLocation, isNull);
      expect(back.yourRole, isNull);
      expect(back.locationBoard, view.locationBoard);
    });

    test('a result view round-trips', () {
      var s = _allVoteFor(_toVoting(_dealWithSpy('p2')), 'p2');
      s = _apply(s, SubmitSpyGuess(s.location));

      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.spyId, view.spyId);
      expect(back.actualLocation, view.actualLocation);
      expect(back.spyGuess, view.spyGuess);
      expect(back.spyWins, view.spyWins);
      expect(back.voteTally, view.voteTally);
    });
  });
}
