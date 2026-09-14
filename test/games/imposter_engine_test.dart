import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/decoy_pairs.dart';
import 'package:no_signal/content/secret_words.dart' show Difficulty;
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/imposter/imposter_engine.dart';
import 'package:no_signal/games/imposter/imposter_state.dart';

const engine = ImposterEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({
  int players = 5,
  int seed = 42,
  String? category,
  String? difficulty,
}) => GameSetup(
  players: _players(players),
  seed: seed,
  categoryId: category,
  difficulty: difficulty,
);

/// Applies a move and fails the test loudly if the engine rejected it.
ImposterState _apply(ImposterState state, ImposterMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

ImposterState _revealAll(ImposterState state) {
  var s = state;
  for (final id in s.playerOrder) {
    s = _apply(s, MarkRevealed(id));
  }
  return s;
}

/// Drives a round to the point where votes can be cast.
ImposterState _toVoting(ImposterState state) {
  var s = _revealAll(state);
  s = _apply(s, const StartDiscussion());
  return _apply(s, const StartVoting());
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

    test('exactly one imposter, and they are a real player', () {
      final s = engine.createInitialState(_setup(players: 6));
      expect(s.playerOrder, contains(s.imposterId));
    });

    test('the imposter gets a decoy word, not a blank', () {
      final s = engine.createInitialState(_setup());

      expect(s.decoyWord, isNotEmpty);
      expect(s.decoyWord, isNot(equals(s.realWord)));
      expect(s.wordFor(s.imposterId), s.decoyWord);
    });

    test('everyone except the imposter shares the same word', () {
      final s = engine.createInitialState(_setup(players: 6));

      final innocents = s.playerOrder
          .where((id) => id != s.imposterId)
          .toList();
      expect(innocents, hasLength(5));
      for (final id in innocents) {
        expect(s.wordFor(id), s.realWord);
      }
    });

    test('the same seed deals an identical round', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));

      expect(a.imposterId, b.imposterId);
      expect(a.realWord, b.realWord);
      expect(a.decoyWord, b.decoyWord);
      expect(a.firstClueGiverIndex, b.firstClueGiverIndex);
    });

    test('different seeds move the imposter around', () {
      final imposters = {
        for (var seed = 0; seed < 60; seed++)
          engine.createInitialState(_setup(players: 5, seed: seed)).imposterId,
      };
      // With 5 players and 60 deals, every seat should come up at least once.
      expect(imposters.length, 5);
    });

    test('the first clue-giver is not always the first player', () {
      final leaders = {
        for (var seed = 0; seed < 60; seed++)
          engine
              .createInitialState(_setup(players: 5, seed: seed))
              .clueOrder
              .first,
      };
      expect(
        leaders.length,
        greaterThan(1),
        reason: 'turn order would be gameable if it never moved',
      );
    });

    test('the imposter can be the first clue-giver', () {
      var found = false;
      for (var seed = 0; seed < 200 && !found; seed++) {
        final s = engine.createInitialState(_setup(players: 5, seed: seed));
        if (s.clueOrder.first == s.imposterId) found = true;
      }
      expect(
        found,
        isTrue,
        reason: 'if leading proved innocence, the game would be broken',
      );
    });

    test('clue order is a rotation of the roster, keeping everyone once', () {
      final s = engine.createInitialState(_setup(players: 6, seed: 3));

      expect(s.clueOrder.toSet(), s.playerOrder.toSet());
      expect(s.clueOrder, hasLength(6));

      final start = s.playerOrder.indexOf(s.clueOrder.first);
      for (var i = 0; i < 6; i++) {
        expect(s.clueOrder[i], s.playerOrder[(start + i) % 6]);
      }
    });

    test('honours the chosen category', () {
      // Asserted against the bank rather than a hardcoded list. The first
      // version of this test froze the eight animal pairs that existed in
      // Step 2, and broke the moment Step 6 added more — a test that fails
      // when content is *added* is testing the wrong thing.
      final animalWords = {
        for (final p in decoyPairsFor(categoryId: 'animal')) ...[
          p.real,
          p.decoy,
        ],
      };

      for (var seed = 0; seed < 30; seed++) {
        final s = engine.createInitialState(
          _setup(seed: seed, category: 'animal'),
        );
        expect(animalWords, contains(s.realWord));
        expect(animalWords, contains(s.decoyWord));
      }
    });

    test('honours the chosen difficulty', () {
      final hardWords = {
        for (final p in decoyPairsFor(difficulty: Difficulty.hard)) ...[
          p.real,
          p.decoy,
        ],
      };

      for (var seed = 0; seed < 30; seed++) {
        final s = engine.createInitialState(
          _setup(seed: seed, difficulty: 'hard'),
        );
        expect(hardWords, contains(s.realWord));
      }
    });

    test('an impossible filter still deals rather than failing', () {
      final s = engine.createInitialState(
        _setup(seed: 3, category: 'nonsense', difficulty: 'hard'),
      );
      expect(s.realWord, isNotEmpty);
      expect(s.decoyWord, isNotEmpty);
      expect(s.realWord, isNot(s.decoyWord));
    });
  });

  group('phase flow', () {
    test('reveal advances to describe only when everyone has looked', () {
      var s = engine.createInitialState(_setup(players: 4));
      expect(s.phase, ImposterPhase.reveal);

      s = _apply(s, const MarkRevealed('p0'));
      s = _apply(s, const MarkRevealed('p1'));
      s = _apply(s, const MarkRevealed('p2'));
      expect(s.phase, ImposterPhase.reveal, reason: 'one player still to go');

      s = _apply(s, const MarkRevealed('p3'));
      expect(s.phase, ImposterPhase.describe);
    });

    test('a player cannot reveal twice', () {
      var s = engine.createInitialState(_setup());
      s = _apply(s, const MarkRevealed('p0'));

      expect(
        engine.applyMove(s, const MarkRevealed('p0')),
        isA<MoveRejected<ImposterState>>(),
      );
    });

    test('unknown players are rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(s, const MarkRevealed('ghost')),
        isA<MoveRejected<ImposterState>>(),
      );
    });

    test('describe -> discuss -> vote -> result', () {
      var s = _revealAll(engine.createInitialState(_setup(players: 4)));
      expect(s.phase, ImposterPhase.describe);

      s = _apply(s, const StartDiscussion());
      expect(s.phase, ImposterPhase.discuss);

      s = _apply(s, const StartVoting());
      expect(s.phase, ImposterPhase.vote);

      s = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p1', accusedId: 'p0'));
      s = _apply(s, const CastVote(voterId: 'p2', accusedId: 'p1'));
      expect(s.phase, ImposterPhase.vote, reason: 'p3 has not voted');

      s = _apply(s, const CastVote(voterId: 'p3', accusedId: 'p1'));
      expect(s.phase, ImposterPhase.result);
      expect(engine.isComplete(s), isTrue);
    });

    test('phase-jumping moves are rejected', () {
      final fresh = engine.createInitialState(_setup());

      // Still in reveal.
      expect(
        engine.applyMove(fresh, const StartVoting()),
        isA<MoveRejected<ImposterState>>(),
      );
      expect(
        engine.applyMove(fresh, const CastVote(voterId: 'p0', accusedId: 'p1')),
        isA<MoveRejected<ImposterState>>(),
      );

      // In describe, you cannot skip straight past discussion.
      final describing = _revealAll(fresh);
      expect(
        engine.applyMove(describing, const StartVoting()),
        isA<MoveRejected<ImposterState>>(),
      );
    });
  });

  group('voting', () {
    test('you cannot vote for yourself, or vote twice', () {
      final s = _toVoting(engine.createInitialState(_setup(players: 4)));

      expect(
        engine.applyMove(s, const CastVote(voterId: 'p0', accusedId: 'p0')),
        isA<MoveRejected<ImposterState>>(),
      );

      final voted = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p1'));
      expect(
        engine.applyMove(voted, const CastVote(voterId: 'p0', accusedId: 'p2')),
        isA<MoveRejected<ImposterState>>(),
      );
    });

    test('plurality decides, and a tie means nobody goes', () {
      var s = _toVoting(engine.createInitialState(_setup(players: 4)));
      s = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p1', accusedId: 'p0'));
      s = _apply(s, const CastVote(voterId: 'p2', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p3', accusedId: 'p0'));

      expect(s.voteTally, {'p1': 2, 'p0': 2});
      expect(s.votedOut, isNull, reason: '2-2 is a tie');
    });

    test('a clear plurality ejects that player', () {
      var s = _toVoting(engine.createInitialState(_setup(players: 4)));
      s = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p2'));
      s = _apply(s, const CastVote(voterId: 'p1', accusedId: 'p2'));
      s = _apply(s, const CastVote(voterId: 'p2', accusedId: 'p0'));
      s = _apply(s, const CastVote(voterId: 'p3', accusedId: 'p1'));

      expect(s.votedOut, 'p2');
    });
  });

  group('scoring', () {
    /// Finds a seed whose imposter is the player we want, so scoring can be
    /// tested against a known deal.
    ImposterState dealWithImposter(String wanted, {int players = 4}) {
      for (var seed = 0; seed < 500; seed++) {
        final s = engine.createInitialState(
          _setup(players: players, seed: seed),
        );
        if (s.imposterId == wanted) return s;
      }
      fail('no seed produced $wanted as imposter');
    }

    test('no score before the round is over', () {
      final s = _toVoting(engine.createInitialState(_setup()));
      expect(engine.roundScores(s), isEmpty);
    });

    test('catching the imposter scores every innocent', () {
      var s = _toVoting(dealWithImposter('p2'));
      s = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p2'));
      s = _apply(s, const CastVote(voterId: 'p1', accusedId: 'p2'));
      s = _apply(s, const CastVote(voterId: 'p2', accusedId: 'p0'));
      s = _apply(s, const CastVote(voterId: 'p3', accusedId: 'p2'));

      expect(s.imposterCaught, isTrue);
      expect(engine.roundScores(s), {
        'p0': ImposterEngine.kInnocentWin,
        'p1': ImposterEngine.kInnocentWin,
        'p3': ImposterEngine.kInnocentWin,
      });
    });

    test('voting out an innocent scores the imposter', () {
      var s = _toVoting(dealWithImposter('p2'));
      s = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p1', accusedId: 'p0'));
      s = _apply(s, const CastVote(voterId: 'p2', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p3', accusedId: 'p1'));

      expect(s.votedOut, 'p1');
      expect(s.imposterCaught, isFalse);
      expect(engine.roundScores(s), {'p2': ImposterEngine.kImposterWin});
    });

    test('a tied vote also scores the imposter', () {
      var s = _toVoting(dealWithImposter('p2'));
      s = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p1', accusedId: 'p0'));
      s = _apply(s, const CastVote(voterId: 'p2', accusedId: 'p1'));
      s = _apply(s, const CastVote(voterId: 'p3', accusedId: 'p0'));

      expect(s.votedOut, isNull);
      expect(engine.roundScores(s), {'p2': ImposterEngine.kImposterWin});
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('a view never exposes who the imposter is before the result', () {
      final dealt = engine.createInitialState(_setup(players: 5));

      for (final phase in [dealt, _revealAll(dealt), _toVoting(dealt)]) {
        for (final id in phase.playerOrder) {
          final view = engine.viewFor(phase, id);
          expect(view.imposterId, isNull);
          expect(view.realWord, isNull);
          expect(view.decoyWord, isNull);
          expect(view.imposterCaught, isNull);
        }
      }
    });

    test('a player sees only their own word', () {
      final s = engine.createInitialState(_setup(players: 5));

      for (final id in s.playerOrder) {
        expect(engine.viewFor(s, id).yourWord, s.wordFor(id));
      }
    });

    test('the imposter is not told they are the imposter', () {
      final s = engine.createInitialState(_setup(players: 5));
      final view = engine.viewFor(s, s.imposterId);

      // Their view is structurally identical to an innocent's — that's the
      // entire game. They must work it out from how their clues land.
      final innocentId = s.playerOrder.firstWhere((id) => id != s.imposterId);
      final innocentView = engine.viewFor(s, innocentId);

      expect(view.imposterId, isNull);
      expect(view.phase, innocentView.phase);
      expect(view.clueOrder, innocentView.clueOrder);
      expect(view.totalPlayers, innocentView.totalPlayers);
    });

    test('the result view reveals everything, to everyone equally', () {
      var s = _toVoting(engine.createInitialState(_setup(players: 4)));
      for (final id in s.playerOrder) {
        final target = s.playerOrder.firstWhere((o) => o != id);
        s = _apply(s, CastVote(voterId: id, accusedId: target));
      }

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.imposterId, s.imposterId);
        expect(view.realWord, s.realWord);
        expect(view.decoyWord, s.decoyWord);
        expect(view.imposterCaught, s.imposterCaught);
        expect(view.voteTally, s.voteTally);
      }
    });

    test('reveal and vote progress counts are visible to all', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _apply(s, const MarkRevealed('p0'));

      final view = engine.viewFor(s, 'p3');
      expect(view.revealedCount, 1);
      expect(view.totalPlayers, 4);
      expect(view.youHaveRevealed, isFalse);
      expect(engine.viewFor(s, 'p0').youHaveRevealed, isTrue);
    });
  });

  group('purity', () {
    test('applyMove does not mutate the state it was given', () {
      final original = engine.createInitialState(_setup(players: 4));
      final revealedBefore = {...original.revealed};
      final votesBefore = {...original.votes};

      engine.applyMove(original, const MarkRevealed('p0'));

      expect(original.revealed, revealedBefore);
      expect(original.votes, votesBefore);
      expect(original.phase, ImposterPhase.reveal);
    });

    test('a rejected move changes nothing at all', () {
      final s = engine.createInitialState(_setup(players: 4));
      final outcome = engine.applyMove(s, const MarkRevealed('ghost'));

      expect(outcome, isA<MoveRejected<ImposterState>>());
      expect(s.revealed, isEmpty);
      expect(s.phase, ImposterPhase.reveal);
    });

    test('replaying the same moves gives the same result', () {
      ImposterState run() {
        var s = _toVoting(engine.createInitialState(_setup(seed: 99)));
        s = _apply(s, const CastVote(voterId: 'p0', accusedId: 'p1'));
        s = _apply(s, const CastVote(voterId: 'p1', accusedId: 'p0'));
        s = _apply(s, const CastVote(voterId: 'p2', accusedId: 'p1'));
        s = _apply(s, const CastVote(voterId: 'p3', accusedId: 'p1'));
        s = _apply(s, const CastVote(voterId: 'p4', accusedId: 'p1'));
        return s;
      }

      final a = run();
      final b = run();
      expect(a.imposterId, b.imposterId);
      expect(a.votedOut, b.votedOut);
      expect(engine.roundScores(a), engine.roundScores(b));
    });
  });

  group('serialisation (needed in Step 8)', () {
    test('moves survive a JSON round trip', () {
      final moves = <ImposterMove>[
        const MarkRevealed('p2'),
        const StartDiscussion(),
        const StartVoting(),
        const CastVote(voterId: 'p1', accusedId: 'p3'),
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

    test('views survive a JSON round trip, including the result payload', () {
      var s = _toVoting(engine.createInitialState(_setup(players: 4)));
      for (final id in s.playerOrder) {
        final target = s.playerOrder.firstWhere((o) => o != id);
        s = _apply(s, CastVote(voterId: id, accusedId: target));
      }

      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.phase, view.phase);
      expect(back.yourWord, view.yourWord);
      expect(back.clueOrder, view.clueOrder);
      expect(back.imposterId, view.imposterId);
      expect(back.realWord, view.realWord);
      expect(back.imposterCaught, view.imposterCaught);
      expect(back.voteTally, view.voteTally);
    });
  });
}
