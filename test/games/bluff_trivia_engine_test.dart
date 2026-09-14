import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/bluff_trivia_questions.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/bluff_trivia/bluff_trivia_engine.dart';
import 'package:no_signal/games/bluff_trivia/bluff_trivia_state.dart';

const engine = BluffTriviaEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

BluffTriviaState _apply(BluffTriviaState state, BluffTriviaMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

/// Everyone but [skip] submits a plausible unique fake this question.
BluffTriviaState _allSubmit(BluffTriviaState state, {Set<PlayerId>? skip}) {
  var s = state;
  var i = 0;
  for (final id in s.playerOrder) {
    if (skip != null && skip.contains(id)) continue;
    s = _apply(s, SubmitFakeAnswer(playerId: id, fakeAnswer: 'Fake answer $i'));
    i++;
  }
  return s;
}

/// Everyone votes for [text], except whoever wrote it (who votes for
/// whatever they can, since they can't vote for their own).
BluffTriviaState _allVoteFor(BluffTriviaState state, String text) {
  var s = state;
  for (final id in s.playerOrder) {
    final choice = s.fakeAnswers[id] == text
        ? s.ballot.firstWhere((b) => b != text)
        : text;
    s = _apply(s, CastVote(playerId: id, chosenAnswer: choice));
  }
  return s;
}

void main() {
  group('dealing', () {
    test('needs at least three players', () {
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 3)),
        returnsNormally,
      );
    });

    test('starts in the submitting phase with no scores yet', () {
      final s = engine.createInitialState(_setup());
      expect(s.phase, BluffTriviaPhase.submitting);
      expect(s.round, 0);
      for (final id in s.playerOrder) {
        expect(s.scores[id], 0);
      }
    });

    test('deals a fixed run of questions, capped by the deck', () {
      final s = engine.createInitialState(_setup());
      expect(s.totalRounds, BluffTriviaEngine.kTotalRounds);
      expect(s.questions.length, s.totalRounds);
      // No repeated questions within a match.
      expect(s.questions.map((q) => q.question).toSet().length, s.totalRounds);
    });

    test('every dealt question comes from the real bank', () {
      final s = engine.createInitialState(_setup());
      final bankQuestions = kBluffTriviaQuestions.map((q) => q.question).toSet();
      for (final q in s.questions) {
        expect(bankQuestions, contains(q.question));
      }
    });

    test('the same seed deals an identical deck and order', () {
      final a = engine.createInitialState(_setup(seed: 7));
      final b = engine.createInitialState(_setup(seed: 7));

      expect(
        a.questions.map((q) => q.question),
        b.questions.map((q) => q.question),
      );
    });

    test('different seeds produce different decks', () {
      final decks = {
        for (var seed = 0; seed < 20; seed++)
          engine
              .createInitialState(_setup(seed: seed))
              .questions
              .map((q) => q.question)
              .join('|'),
      };
      expect(decks.length, greaterThan(1));
    });
  });

  group('submitting phase', () {
    test('a blank or whitespace-only answer is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(
          s,
          const SubmitFakeAnswer(playerId: 'p0', fakeAnswer: '   '),
        ),
        isA<MoveRejected<BluffTriviaState>>(),
      );
      expect(s.fakeAnswers, isEmpty);
    });

    test('an answer matching the real answer is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(
          s,
          SubmitFakeAnswer(playerId: 'p0', fakeAnswer: s.realAnswer),
        ),
        isA<MoveRejected<BluffTriviaState>>(),
      );
      // Case-insensitive and untrimmed variants are caught too.
      expect(
        engine.applyMove(
          s,
          SubmitFakeAnswer(
            playerId: 'p0',
            fakeAnswer: '  ${s.realAnswer.toUpperCase()}  ',
          ),
        ),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });

    test('a duplicate fake answer text is rejected', () {
      var s = engine.createInitialState(_setup());
      s = _apply(
        s,
        const SubmitFakeAnswer(playerId: 'p0', fakeAnswer: 'Bananas'),
      );
      expect(
        engine.applyMove(
          s,
          const SubmitFakeAnswer(playerId: 'p1', fakeAnswer: 'bananas'),
        ),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });

    test('submitting twice is rejected', () {
      var s = engine.createInitialState(_setup());
      s = _apply(
        s,
        const SubmitFakeAnswer(playerId: 'p0', fakeAnswer: 'First'),
      );
      expect(
        engine.applyMove(
          s,
          const SubmitFakeAnswer(playerId: 'p0', fakeAnswer: 'Second'),
        ),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });

    test('voting before everyone has submitted is rejected', () {
      final s = engine.createInitialState(_setup());
      expect(
        engine.applyMove(
          s,
          const CastVote(playerId: 'p0', chosenAnswer: 'Anything'),
        ),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });

    test('phase moves to voting once everyone has submitted, ballot built', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final s = _allSubmit(dealt);

      expect(s.phase, BluffTriviaPhase.voting);
      // Ballot = every fake + the real answer.
      expect(s.ballot.length, 5);
      expect(s.ballot, containsAll(s.fakeAnswers.values));
      expect(s.ballot, contains(s.realAnswer));
    });
  });

  group('voting phase', () {
    test('self-voting is rejected', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final s = _allSubmit(dealt);
      final own = s.fakeAnswers['p0']!;

      expect(
        engine.applyMove(s, CastVote(playerId: 'p0', chosenAnswer: own)),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });

    test('voting for text not on the ballot is rejected', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final s = _allSubmit(dealt);

      expect(
        engine.applyMove(
          s,
          const CastVote(playerId: 'p0', chosenAnswer: 'Not on the ballot'),
        ),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });

    test('voting twice is rejected', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      var s = _allSubmit(dealt);
      final target = s.ballot.firstWhere((b) => b != s.fakeAnswers['p0']);
      s = _apply(s, CastVote(playerId: 'p0', chosenAnswer: target));

      expect(
        engine.applyMove(s, CastVote(playerId: 'p0', chosenAnswer: target)),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });

    test('submitting during voting is rejected', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final s = _allSubmit(dealt);

      expect(
        engine.applyMove(
          s,
          const SubmitFakeAnswer(playerId: 'p0', fakeAnswer: 'Too late'),
        ),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });

    test('phase moves to reveal once everyone has voted, scores banked', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final submitted = _allSubmit(dealt);
      final s = _allVoteFor(submitted, submitted.realAnswer);

      expect(s.phase, BluffTriviaPhase.reveal);
      // Everyone who voted the real answer scores kRealAnswerPoints.
      for (final id in s.playerOrder) {
        expect(s.scores[id], BluffTriviaEngine.kRealAnswerPoints);
      }
    });
  });

  group('scoring', () {
    test('no score before the question is resolved', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      expect(engine.roundScores(_allSubmit(dealt)), isEmpty);
    });

    test('real-answer voters each get kRealAnswerPoints', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final submitted = _allSubmit(dealt);
      final s = _allVoteFor(submitted, submitted.realAnswer);

      final delta = s.questionScores();
      for (final id in s.playerOrder) {
        expect(delta[id], BluffTriviaEngine.kRealAnswerPoints);
      }
    });

    test('a bluffer gets kFooledVoterPoints per player fooled', () {
      // Five players so p0 has a fake to vote for (p4's) that isn't its own
      // bluff, the real answer, or one of the players this test is pinning
      // to an exact score — with only four players every legal vote for p0
      // would land on a fake this test also asserts about, conflating the
      // fooled-voter bonus this test is isolating with another one.
      var s = _allSubmit(engine.createInitialState(_setup(players: 5)));
      final bluff = s.fakeAnswers['p0']!;

      // p1 and p2 fall for p0's fake; p3 gets it right; p0 votes for p4's
      // fake, deliberately avoiding its own bluff and the real answer, so
      // this assertion isolates the fooled-voter bonus from the
      // real-answer bonus.
      s = _apply(s, CastVote(playerId: 'p1', chosenAnswer: bluff));
      s = _apply(s, CastVote(playerId: 'p2', chosenAnswer: bluff));
      s = _apply(s, CastVote(playerId: 'p3', chosenAnswer: s.realAnswer));
      final ownChoice = s.fakeAnswers['p4']!;
      s = _apply(s, CastVote(playerId: 'p0', chosenAnswer: ownChoice));
      // p4 falls for the same bluff p1 and p2 did, rather than the real
      // answer, so p4's own score (unasserted here — it's just the vote
      // sink for p0) never touches p3's real-answer-only total.
      s = _apply(s, CastVote(playerId: 'p4', chosenAnswer: bluff));

      expect(s.phase, BluffTriviaPhase.reveal);
      expect(s.scores['p0'], 3 * BluffTriviaEngine.kFooledVoterPoints);
      expect(s.scores['p3'], BluffTriviaEngine.kRealAnswerPoints);
      expect(s.scores['p1'], 0);
      expect(s.scores['p2'], 0);
    });

    test('advancing before the reveal is rejected', () {
      final s = _allSubmit(engine.createInitialState(_setup(players: 4)));
      expect(
        engine.applyMove(s, const AdvanceQuestion()),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });
  });

  group('round advancement and match end', () {
    BluffTriviaState resolveOneQuestion(BluffTriviaState s) {
      final submitted = _allSubmit(s);
      return _allVoteFor(submitted, submitted.realAnswer);
    }

    test('AdvanceQuestion moves to the next question and resets per-question state', () {
      var s = engine.createInitialState(_setup(players: 4, seed: 3));
      s = resolveOneQuestion(s);
      final firstQuestion = s.currentQuestion.question;
      final scoresAfterOne = Map.of(s.scores);

      s = _apply(s, const AdvanceQuestion());

      expect(s.round, 1);
      expect(s.phase, BluffTriviaPhase.submitting);
      expect(s.fakeAnswers, isEmpty);
      expect(s.votes, isEmpty);
      expect(s.ballot, isEmpty);
      expect(s.currentQuestion.question, isNot(firstQuestion));
      // Scores carry over, they are not reset per question.
      expect(s.scores, scoresAfterOne);
    });

    test('the match completes only after the final question\'s reveal', () {
      var s = engine.createInitialState(_setup(players: 3, seed: 9));
      final total = s.totalRounds;

      for (var q = 0; q < total; q++) {
        s = resolveOneQuestion(s);
        expect(engine.isComplete(s), q == total - 1);
        if (q < total - 1) {
          s = _apply(s, const AdvanceQuestion());
        }
      }

      expect(engine.isComplete(s), isTrue);
      expect(engine.roundScores(s), s.scores);
    });

    test('advancing past the final question is rejected', () {
      var s = engine.createInitialState(_setup(players: 3, seed: 9));
      for (var q = 0; q < s.totalRounds; q++) {
        s = resolveOneQuestion(s);
        if (q < s.totalRounds - 1) s = _apply(s, const AdvanceQuestion());
      }

      expect(
        engine.applyMove(s, const AdvanceQuestion()),
        isA<MoveRejected<BluffTriviaState>>(),
      );
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('nobody is told the real answer before the reveal', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final submitted = _allSubmit(dealt);

      for (final phaseState in [dealt, submitted]) {
        for (final id in phaseState.playerOrder) {
          final view = engine.viewFor(phaseState, id);
          expect(view.realAnswer, isNull);
          expect(view.authors, isNull);
          expect(view.voteTally, isNull);
          expect(view.votes, isNull);
          expect(view.questionScores, isNull);
          expect(view.totalScores, isNull);
        }
      }
    });

    test('a player sees only their own fake answer, never anyone else\'s', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = _apply(
        s,
        const SubmitFakeAnswer(playerId: 'p0', fakeAnswer: 'Only mine'),
      );

      final ownView = engine.viewFor(s, 'p0');
      expect(ownView.yourFakeAnswer, 'Only mine');

      for (final id in ['p1', 'p2', 'p3']) {
        final view = engine.viewFor(s, id);
        expect(view.yourFakeAnswer, isNull);
      }
    });

    test('the ballot is null during submitting, public but unattributed during voting', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      for (final id in dealt.playerOrder) {
        expect(engine.viewFor(dealt, id).ballot, isNull);
      }

      final voting = _allSubmit(dealt);
      for (final id in voting.playerOrder) {
        final view = engine.viewFor(voting, id);
        expect(view.ballot, isNotNull);
        expect(view.ballot!.toSet(), voting.ballot.toSet());
        // Unattributed: the view type has no per-entry author field outside
        // of the reveal-only `authors` map, which stays null here.
        expect(view.authors, isNull);
      }
    });

    test('the reveal view tells everyone the same story', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final submitted = _allSubmit(dealt);
      final s = _allVoteFor(submitted, submitted.realAnswer);

      for (final id in s.playerOrder) {
        final view = engine.viewFor(s, id);
        expect(view.realAnswer, s.realAnswer);
        expect(view.authors, {
          for (final text in s.ballot) text: s.authorOf(text),
        });
        expect(view.voteTally, s.voteTally);
        expect(view.votes, s.votes);
        expect(view.questionScores, s.questionScores());
        expect(view.totalScores, s.scores);
      }
    });
  });

  group('purity', () {
    test('applyMove does not mutate the state it was given', () {
      final original = engine.createInitialState(_setup(players: 4));
      engine.applyMove(
        original,
        const SubmitFakeAnswer(playerId: 'p0', fakeAnswer: 'Something'),
      );

      expect(original.fakeAnswers, isEmpty);
      expect(original.phase, BluffTriviaPhase.submitting);
    });

    test('a rejected move changes nothing', () {
      final s = engine.createInitialState(_setup(players: 4));
      final outcome = engine.applyMove(
        s,
        const SubmitFakeAnswer(playerId: 'ghost', fakeAnswer: 'x'),
      );

      expect(outcome, isA<MoveRejected<BluffTriviaState>>());
      expect(s.fakeAnswers, isEmpty);
    });
  });

  group('serialisation (needed in Step 8)', () {
    test('moves survive a JSON round trip', () {
      final moves = <BluffTriviaMove>[
        const SubmitFakeAnswer(playerId: 'p0', fakeAnswer: 'Bananas'),
        const CastVote(playerId: 'p1', chosenAnswer: 'Bananas'),
        const AdvanceQuestion(),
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

    test('a submitting-phase view round-trips with its nulls intact', () {
      final s = engine.createInitialState(_setup(players: 4));
      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.phase, BluffTriviaPhase.submitting);
      expect(back.ballot, isNull);
      expect(back.realAnswer, isNull);
      expect(back.yourFakeAnswer, isNull);
    });

    test('a reveal view round-trips', () {
      final dealt = engine.createInitialState(_setup(players: 4));
      final submitted = _allSubmit(dealt);
      final s = _allVoteFor(submitted, submitted.realAnswer);

      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.realAnswer, view.realAnswer);
      expect(back.authors, view.authors);
      expect(back.voteTally, view.voteTally);
      expect(back.votes, view.votes);
      expect(back.questionScores, view.questionScores);
      expect(back.totalScores, view.totalScores);
    });
  });
}
