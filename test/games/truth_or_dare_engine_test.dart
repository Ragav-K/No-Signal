import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/content/prompts.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/truth_or_dare/truth_or_dare_engine.dart';
import 'package:no_signal/games/truth_or_dare/truth_or_dare_state.dart';

// One game per test file, deliberately.
//
// Truth or Dare and Never Have I Ever both define a move called `EndGame`.
// That is fine in the app — each lives in its own library and nothing imports
// two games at once — but a combined test file has to import both and the
// names collide. Splitting per game keeps the move names short and readable
// inside each engine, which is where they are actually read.

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 4, int seed = 42}) =>
    GameSetup(players: _players(players), seed: seed);

/// Applies a move, failing loudly if the engine rejected it.
S _apply<S extends Object, M extends Object, V extends Object>(
  GameEngine<S, M, V> engine,
  S state,
  M move,
) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

void main() {
  // ==================================================== Truth or Dare
  group('Truth or Dare', () {
    const engine = TruthOrDareEngine();

    TruthOrDareState apply(TruthOrDareState s, TruthOrDareMove m) =>
        _apply(engine, s, m);

    test('needs two players', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 2)),
        returnsNormally,
      );
    });

    test('does not always start on the first player', () {
      final starters = {
        for (var seed = 0; seed < 40; seed++)
          engine
              .createInitialState(_setup(players: 4, seed: seed))
              .currentPlayer,
      };
      expect(starters.length, greaterThan(1));
    });

    test('drawing a truth takes it out of the deck', () {
      var s = engine.createInitialState(_setup());
      final before = s.truthDeck.length;

      s = apply(s, const ChoosePrompt(PromptKind.truth));

      expect(s.phase, TruthOrDarePhase.prompt);
      expect(s.currentKind, PromptKind.truth);
      expect(kTruths, contains(s.currentPrompt));
      expect(s.truthDeck.length, before - 1);
      expect(s.dareDeck.length, kDares.length, reason: 'dares untouched');
    });

    test('prompts do not repeat until the deck is exhausted', () {
      var s = engine.createInitialState(_setup());
      final seen = <String>{};

      for (var i = 0; i < kTruths.length; i++) {
        s = apply(s, const ChoosePrompt(PromptKind.truth));
        expect(
          seen.add(s.currentPrompt!),
          isTrue,
          reason: '"${s.currentPrompt}" came up twice',
        );
        s = apply(s, const ResolvePrompt(completed: true));
      }
    });

    test('an exhausted deck reshuffles instead of failing', () {
      var s = engine.createInitialState(_setup());
      for (var i = 0; i < kDares.length; i++) {
        s = apply(s, const ChoosePrompt(PromptKind.dare));
        s = apply(s, const ResolvePrompt(completed: true));
      }
      expect(s.dareDeck, isEmpty);

      // Running out of dares must never end the evening.
      s = apply(s, const ChoosePrompt(PromptKind.dare));
      expect(s.currentPrompt, isNotNull);
    });

    test('turn passes to the next player after resolving', () {
      var s = engine.createInitialState(_setup(players: 4));
      final first = s.currentPlayer;

      s = apply(s, const ChoosePrompt(PromptKind.truth));
      s = apply(s, const ResolvePrompt(completed: true));

      expect(s.currentPlayer, isNot(first));
      expect(s.phase, TruthOrDarePhase.choosing);
      expect(s.currentPrompt, isNull, reason: 'prompt cleared for next player');
    });

    test('completed and passed are tallied separately', () {
      var s = engine.createInitialState(_setup(players: 2));
      final a = s.currentPlayer;

      s = apply(s, const ChoosePrompt(PromptKind.dare));
      s = apply(s, const ResolvePrompt(completed: true));

      final b = s.currentPlayer;
      s = apply(s, const ChoosePrompt(PromptKind.truth));
      s = apply(s, const ResolvePrompt(completed: false));

      expect(s.daresDone[a], 1);
      expect(s.passed[b], 1);
      expect(s.completedBy(b), 0);
    });

    test('a dare is worth more than a truth', () {
      var s = engine.createInitialState(_setup(players: 2));
      final a = s.currentPlayer;

      s = apply(s, const ChoosePrompt(PromptKind.dare));
      s = apply(s, const ResolvePrompt(completed: true));

      final b = s.currentPlayer;
      s = apply(s, const ChoosePrompt(PromptKind.truth));
      s = apply(s, const ResolvePrompt(completed: true));

      s = apply(s, const EndGame());
      final scores = engine.roundScores(s);

      expect(scores[a], TruthOrDareEngine.kDareWin);
      expect(scores[b], TruthOrDareEngine.kTruthWin);
      expect(scores[a], greaterThan(scores[b]!));
    });

    test('chickening out scores nothing', () {
      var s = engine.createInitialState(_setup(players: 2));
      s = apply(s, const ChoosePrompt(PromptKind.dare));
      s = apply(s, const ResolvePrompt(completed: false));
      s = apply(s, const EndGame());

      expect(engine.roundScores(s), isEmpty);
    });

    test('out-of-phase moves are rejected', () {
      final fresh = engine.createInitialState(_setup());

      expect(
        engine.applyMove(fresh, const ResolvePrompt(completed: true)),
        isA<MoveRejected<TruthOrDareState>>(),
      );

      final prompted = apply(fresh, const ChoosePrompt(PromptKind.truth));
      expect(
        engine.applyMove(prompted, const ChoosePrompt(PromptKind.dare)),
        isA<MoveRejected<TruthOrDareState>>(),
      );

      final done = apply(prompted, const EndGame());
      expect(
        engine.applyMove(done, const EndGame()),
        isA<MoveRejected<TruthOrDareState>>(),
      );
    });

    test('every player sees exactly the same view — nothing is secret', () {
      var s = engine.createInitialState(_setup(players: 4));
      s = apply(s, const ChoosePrompt(PromptKind.dare));

      final views = s.playerOrder.map((id) => engine.viewFor(s, id)).toList();
      for (final v in views) {
        expect(v.currentPrompt, views.first.currentPrompt);
        expect(v.currentPlayer, views.first.currentPlayer);
      }
    });

    test('moves survive a JSON round trip', () {
      for (final m in <TruthOrDareMove>[
        const ChoosePrompt(PromptKind.truth),
        const ChoosePrompt(PromptKind.dare),
        const ResolvePrompt(completed: true),
        const ResolvePrompt(completed: false),
        const EndGame(),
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
  });
}
