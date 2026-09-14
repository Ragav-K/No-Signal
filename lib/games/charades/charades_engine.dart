// PURE DART. No Flutter imports.
import 'dart:math';

import '../../content/secret_words.dart';
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'charades_state.dart';

class CharadesEngine
    implements GameEngine<CharadesState, CharadesMove, CharadesView> {
  const CharadesEngine();

  /// Two is enough: one holds the phone, one acts it out.
  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => null;

  /// Per word the holder got.
  static const kPerCorrect = 1;

  @override
  CharadesState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Charades needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final order = setup.players.map((p) => p.id).toList();

    final pool = secretWordsFor(
      categoryId: setup.categoryId,
      difficulty: _difficultyFrom(setup.difficulty),
    ).map((w) => w.text).toList()..shuffle(rng);

    return CharadesState(
      playerOrder: order,
      holderId: order[rng.nextInt(order.length)],
      deck: pool.sublist(1),
      currentWord: pool.first,
      calls: const [],
      phase: CharadesPhase.ready,
    );
  }

  static Difficulty? _difficultyFrom(String? raw) => switch (raw) {
    'easy' => Difficulty.easy,
    'medium' => Difficulty.medium,
    'hard' => Difficulty.hard,
    _ => null,
  };

  @override
  MoveOutcome<CharadesState> applyMove(CharadesState state, CharadesMove move) {
    switch (move) {
      case StartPlaying():
        if (state.phase != CharadesPhase.ready) {
          return const MoveRejected('The round has already started');
        }
        return MoveAccepted(state.copyWith(phase: CharadesPhase.playing));

      case MarkCorrect():
        if (state.phase != CharadesPhase.playing) {
          return const MoveRejected('The round is not running');
        }
        return MoveAccepted(_advance(state, correct: true));

      case MarkPassed():
        if (state.phase != CharadesPhase.playing) {
          return const MoveRejected('The round is not running');
        }
        return MoveAccepted(_advance(state, correct: false));

      case EndRound():
        if (state.phase == CharadesPhase.result) {
          return const MoveRejected('The round is already over');
        }
        return MoveAccepted(state.copyWith(phase: CharadesPhase.result));
    }
  }

  /// Record the call and flip to the next word.
  CharadesState _advance(CharadesState state, {required bool correct}) {
    final calls = [
      ...state.calls,
      CharadesCall(word: state.currentWord, correct: correct),
    ];

    // A fast group can burn through sixty words in a minute. Reshuffling beats
    // ending the round on "no more words", which reads as a crash.
    if (state.deck.isEmpty) {
      final refilled = [...kSecretWords.map((w) => w.text)]
        ..shuffle(Random(calls.length));
      return state.copyWith(
        calls: calls,
        currentWord: refilled.first,
        deck: refilled.sublist(1),
      );
    }

    return state.copyWith(
      calls: calls,
      currentWord: state.deck.first,
      deck: state.deck.sublist(1),
    );
  }

  @override
  CharadesView viewFor(CharadesState state, PlayerId viewer) {
    final isResult = state.phase == CharadesPhase.result;

    return CharadesView(
      phase: state.phase,
      holderId: state.holderId,
      youAreHolding: viewer == state.holderId,
      currentWord: state.currentWord,
      correctCount: state.correctCount,
      passedCount: state.passedCount,
      wordsLeft: state.deck.length,
      totalPlayers: state.playerOrder.length,
      calls: isResult ? state.calls : null,
    );
  }

  @override
  bool isComplete(CharadesState state) => state.phase == CharadesPhase.result;

  @override
  Map<PlayerId, int> roundScores(CharadesState state) {
    if (!isComplete(state)) return const {};

    final points = state.correctCount * kPerCorrect;
    if (points == 0) return const {};

    // The holder scores. The actors did the work, but rotating the holder each
    // round is what evens it out — and splitting points across a whole team
    // makes the scoreboard meaningless.
    return {state.holderId: points};
  }

  // --- Serialisation for Step 8 ---

  @override
  MoveAuthority authorityOf(CharadesState state, CharadesMove move) =>
      switch (move) {
        // Every one of these is somebody tapping the phone that is being held
        // up to a forehead. There is no personal move in charades.
        StartPlaying() => const HostOnly(),
        MarkCorrect() => const HostOnly(),
        MarkPassed() => const HostOnly(),
        EndRound() => const HostOnly(),
      };

  @override
  Map<String, Object?> moveToJson(CharadesMove move) => switch (move) {
    StartPlaying() => {'type': 'start'},
    MarkCorrect() => {'type': 'correct'},
    MarkPassed() => {'type': 'passed'},
    EndRound() => {'type': 'end'},
  };

  @override
  CharadesMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'start' => const StartPlaying(),
        'correct' => const MarkCorrect(),
        'passed' => const MarkPassed(),
        'end' => const EndRound(),
        final unknown => throw ArgumentError(
          'Unknown Charades move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(CharadesView view) => {
    'phase': view.phase.name,
    'holderId': view.holderId,
    'youAreHolding': view.youAreHolding,
    'currentWord': view.currentWord,
    'correctCount': view.correctCount,
    'passedCount': view.passedCount,
    'wordsLeft': view.wordsLeft,
    'totalPlayers': view.totalPlayers,
    'calls': view.calls?.map((c) => c.toJson()).toList(),
  };

  @override
  CharadesView viewFromJson(Map<String, Object?> json) => CharadesView(
    phase: CharadesPhase.values.byName(json['phase']! as String),
    holderId: json['holderId']! as PlayerId,
    youAreHolding: json['youAreHolding']! as bool,
    currentWord: json['currentWord']! as String,
    correctCount: json['correctCount']! as int,
    passedCount: json['passedCount']! as int,
    wordsLeft: json['wordsLeft']! as int,
    totalPlayers: json['totalPlayers']! as int,
    calls: (json['calls'] as List?)
        ?.map((e) => CharadesCall.fromJson(e as Map<String, Object?>))
        .toList(),
  );
}
