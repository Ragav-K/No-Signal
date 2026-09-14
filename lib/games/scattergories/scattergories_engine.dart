// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/scattergories_categories.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'scattergories_state.dart';

class ScattergoriesEngine
    implements
        GameEngine<ScattergoriesState, ScattergoriesMove, ScattergoriesView> {
  const ScattergoriesEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 8;

  /// Best of three: enough for the scoreboard to mean something, short enough
  /// that a pass-and-play group doesn't stall out on round four.
  static const kTotalRounds = 3;

  /// A unique, non-blank answer. Matching every other player at the table
  /// means everyone forfeits the slot — see [_scoreRound] for why.
  static const kUniquePoints = 1;

  @override
  ScattergoriesState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Scattergories needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();
    final (letter, categories) = _dealRound(setup.seed, 1);

    return ScattergoriesState(
      playerOrder: order,
      seed: setup.seed,
      round: 1,
      letter: letter,
      categories: categories,
      answers: const {},
      phase: ScattergoriesPhase.writing,
      currentWriter: order.first,
      lastRoundScores: const {},
      scores: const {},
    );
  }

  /// Deterministic letter + category pick for a given round.
  ///
  /// Same pattern as `LudoEngine.diceFor`: derive a fresh `Random` from
  /// `seed + round` (salted so round 1's roll and round 2's roll don't
  /// collide) rather than threading a stateful RNG through [ScattergoriesState].
  /// Two calls with the same seed and round always produce the same letter
  /// and the same categories — required for tests, and for a rejoining
  /// client in Step 9 to agree with the host about what round 2 looks like.
  static (String, List<String>) _dealRound(int seed, int round) {
    final rng = Random(seed + _roundSalt * round);

    final letter =
        kScattergoriesLetters[rng.nextInt(kScattergoriesLetters.length)];

    final pool = [...kScattergoriesCategories]..shuffle(rng);
    final categories = pool.take(kScattergoriesCategoriesPerRound).toList();

    return (letter, categories);
  }

  static const _roundSalt = 104729; // an arbitrary large prime, as in Ludo.

  @override
  MoveOutcome<ScattergoriesState> applyMove(
    ScattergoriesState state,
    ScattergoriesMove move,
  ) {
    switch (move) {
      case SubmitAnswers(:final playerId, :final answers):
        if (state.phase != ScattergoriesPhase.writing) {
          return const MoveRejected('This round is not being written');
        }
        if (playerId != state.currentWriter) {
          return const MoveRejected('It is not your turn to write');
        }
        if (state.answers.containsKey(playerId)) {
          return const MoveRejected('You have already submitted this round');
        }

        final updatedAnswers = {...state.answers, playerId: answers};
        final nextIndex = state.playerOrder.indexOf(playerId) + 1;

        if (nextIndex >= state.playerOrder.length) {
          // Last player in — score immediately and move to reviewing. See
          // the doc comment on [roundScores] for why this is folded into the
          // same move instead of a separate ScoreRound step.
          final delta = _scoreRound(state.categories, updatedAnswers);
          final totals = {...state.scores};
          delta.forEach((id, pts) => totals[id] = (totals[id] ?? 0) + pts);

          return MoveAccepted(
            state.copyWith(
              answers: updatedAnswers,
              phase: ScattergoriesPhase.reviewing,
              lastRoundScores: delta,
              scores: totals,
            ),
          );
        }

        return MoveAccepted(
          state.copyWith(
            answers: updatedAnswers,
            currentWriter: state.playerOrder[nextIndex],
          ),
        );

      case NextRound():
        if (state.phase != ScattergoriesPhase.reviewing) {
          return const MoveRejected('This round has not finished yet');
        }

        if (state.round >= kTotalRounds) {
          return MoveAccepted(state.copyWith(phase: ScattergoriesPhase.done));
        }

        final nextRound = state.round + 1;
        final (letter, categories) = _dealRound(state.seed, nextRound);

        return MoveAccepted(
          state.copyWith(
            round: nextRound,
            letter: letter,
            categories: categories,
            answers: const {},
            phase: ScattergoriesPhase.writing,
            currentWriter: state.playerOrder.first,
          ),
        );
    }
  }

  /// Auto-score a finished round.
  ///
  /// This replaces the human "read them out and argue about it" judging
  /// pass with a flat rule: trim whitespace, lowercase, and compare. Two
  /// answers that match after that count as a duplicate and **both**
  /// players lose the slot — that's the actual Scattergories rule, not a
  /// simplification of it. What *is* simplified is everything a human judge
  /// would normally catch: misspellings, "Chennai" vs "Madras", singular vs
  /// plural. Those are judged as distinct answers here, because the app has
  /// no way to know they're the "same" word without a house-rules argument
  /// it can't referee. A blank slot (empty after trimming) never scores,
  /// win or lose.
  Map<PlayerId, int> _scoreRound(
    List<String> categories,
    Map<PlayerId, List<String>> answers,
  ) {
    final totals = <PlayerId, int>{};

    for (var c = 0; c < categories.length; c++) {
      // Normalised answer -> which players wrote it, for this one category.
      final byNormalised = <String, List<PlayerId>>{};

      answers.forEach((playerId, sheet) {
        final raw = c < sheet.length ? sheet[c] : '';
        final normalised = raw.trim().toLowerCase();
        if (normalised.isEmpty) return;
        byNormalised.putIfAbsent(normalised, () => []).add(playerId);
      });

      for (final owners in byNormalised.values) {
        if (owners.length == 1) {
          final id = owners.first;
          totals[id] = (totals[id] ?? 0) + kUniquePoints;
        }
        // owners.length > 1: everyone matched, everyone forfeits the slot.
      }
    }

    return totals;
  }

  @override
  ScattergoriesView viewFor(ScattergoriesState state, PlayerId viewer) {
    final revealed = state.phase != ScattergoriesPhase.writing;

    return ScattergoriesView(
      phase: state.phase,
      round: state.round,
      totalRounds: kTotalRounds,
      letter: state.letter,
      categories: state.categories,
      currentWriter: state.currentWriter,
      totalPlayers: state.playerOrder.length,
      submittedCount: state.answers.length,
      // Only once the round is done writing does anyone see anyone's sheet —
      // including their own, which the writing screen already holds locally.
      answers: revealed ? state.answers : null,
      lastRoundScores: state.lastRoundScores,
      scores: state.scores,
    );
  }

  @override
  bool isComplete(ScattergoriesState state) =>
      state.phase == ScattergoriesPhase.done;

  /// **Points scored in the round that just finished — a delta, not the
  /// running total — matching the convention every other engine in this app
  /// follows** (see the doc comment on `GameEngine.roundScores` and
  /// `CharadesEngine`/`BombPassEngine`, whose `roundScores` are likewise only
  /// ever "this round's" points; `SessionController.applyRoundScores` is the
  /// one place totals get accumulated).
  ///
  /// The wrinkle specific to this game: a *match* here spans
  /// [kTotalRounds] rounds inside one engine session, unlike Charades or
  /// Bomb pass where one engine session is one round. So this can't simply
  /// return `{}` until `isComplete` — the screen needs a real delta to hand
  /// `SessionController.applyRoundScores` after *each* round, the moment
  /// that round reaches [ScattergoriesPhase.reviewing], not just once at the
  /// very end. [ScattergoriesState.lastRoundScores] already holds exactly
  /// that (set by [applyMove] the instant a round finishes scoring), so this
  /// simply surfaces it once writing has finished for the round — including
  /// after the final round, when [isComplete] is also true.
  @override
  Map<PlayerId, int> roundScores(ScattergoriesState state) {
    if (state.phase == ScattergoriesPhase.writing) return const {};
    return state.lastRoundScores;
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(
    ScattergoriesState state,
    ScattergoriesMove move,
  ) => switch (move) {
    SubmitAnswers(:final playerId) => AuthoredBy(playerId),
    NextRound() => const HostOnly(),
  };

  @override
  Map<String, Object?> moveToJson(ScattergoriesMove move) => switch (move) {
    SubmitAnswers(:final playerId, :final answers) => {
      'type': 'submit',
      'playerId': playerId,
      'answers': answers,
    },
    NextRound() => {'type': 'next'},
  };

  @override
  ScattergoriesMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'submit' => SubmitAnswers(
          json['playerId']! as PlayerId,
          (json['answers']! as List).cast<String>(),
        ),
        'next' => const NextRound(),
        final unknown => throw ArgumentError(
          'Unknown Scattergories move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(ScattergoriesView view) => {
    'phase': view.phase.name,
    'round': view.round,
    'totalRounds': view.totalRounds,
    'letter': view.letter,
    'categories': view.categories,
    'currentWriter': view.currentWriter,
    'totalPlayers': view.totalPlayers,
    'submittedCount': view.submittedCount,
    'answers': view.answers?.map((k, v) => MapEntry(k, v)),
    'lastRoundScores': view.lastRoundScores,
    'scores': view.scores,
  };

  @override
  ScattergoriesView viewFromJson(Map<String, Object?> json) =>
      ScattergoriesView(
        phase: ScattergoriesPhase.values.byName(json['phase']! as String),
        round: json['round']! as int,
        totalRounds: json['totalRounds']! as int,
        letter: json['letter']! as String,
        categories: (json['categories']! as List).cast<String>(),
        currentWriter: json['currentWriter']! as PlayerId,
        totalPlayers: json['totalPlayers']! as int,
        submittedCount: json['submittedCount']! as int,
        answers: (json['answers'] as Map?)?.map(
          (k, v) => MapEntry(k as PlayerId, (v as List).cast<String>()),
        ),
        lastRoundScores: (json['lastRoundScores']! as Map).map(
          (k, v) => MapEntry(k as PlayerId, v as int),
        ),
        scores: (json['scores']! as Map).map(
          (k, v) => MapEntry(k as PlayerId, v as int),
        ),
      );
}
