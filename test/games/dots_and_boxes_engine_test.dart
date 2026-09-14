import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/dots_and_boxes/dots_and_boxes_engine.dart';
import 'package:no_signal/games/dots_and_boxes/dots_and_boxes_state.dart';

const engine = DotsAndBoxesEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 2, int seed = 1}) =>
    GameSetup(players: _players(players), seed: seed);

DotsAndBoxesState _apply(DotsAndBoxesState state, DotsAndBoxesMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(DotsAndBoxesState state, DotsAndBoxesMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

void main() {
  group('the board at the start', () {
    test('no lines drawn, nobody owns a box', () {
      final state = engine.createInitialState(_setup());
      expect(state.hEdges, isEmpty);
      expect(state.vEdges, isEmpty);
      expect(state.boxOwners, isEmpty);
      expect(state.isFinished, isFalse);
    });

    test('p0 goes first', () {
      final state = engine.createInitialState(_setup());
      expect(state.currentPlayer, 'p0');
    });

    test('refuses a table that is too small or too large', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 5)),
        throwsArgumentError,
      );
    });
  });

  group('illegal moves are refused, not thrown', () {
    late DotsAndBoxesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('drawing out of turn', () {
      expect(
        _rejection(base, const DrawHEdge(playerId: 'p1', edge: HEdge(0, 0))),
        contains('Not your turn'),
      );
    });

    test('drawing an edge that is already drawn', () {
      final state = _apply(
        base,
        const DrawHEdge(playerId: 'p0', edge: HEdge(0, 0)),
      );
      // Completing nothing hands the turn to p1, who now tries the same edge.
      expect(
        _rejection(state, DrawHEdge(playerId: state.currentPlayer, edge: const HEdge(0, 0))),
        contains('already drawn'),
      );
    });

    test('a vertical edge already drawn is refused the same way', () {
      final state = _apply(
        base,
        const DrawVEdge(playerId: 'p0', edge: VEdge(0, 0)),
      );
      expect(
        _rejection(state, DrawVEdge(playerId: state.currentPlayer, edge: const VEdge(0, 0))),
        contains('already drawn'),
      );
    });

    test('anything at all once the board is full', () {
      var state = base;
      // Fill every edge except one, alternating turns naturally, using the
      // "no box completed" property where possible is fiddly to hand-craft,
      // so instead drive the engine directly through a full, legal game and
      // then assert the finished board refuses further moves.
      for (var row = 0; row < kDots; row++) {
        for (var col = 0; col < kBoxesPerSide; col++) {
          final edge = HEdge(row, col);
          if (state.hEdgeDrawn(edge)) continue;
          state = _apply(
            state,
            DrawHEdge(playerId: state.currentPlayer, edge: edge),
          );
        }
      }
      for (var row = 0; row < kBoxesPerSide; row++) {
        for (var col = 0; col < kDots; col++) {
          final edge = VEdge(row, col);
          if (state.vEdgeDrawn(edge)) continue;
          state = _apply(
            state,
            DrawVEdge(playerId: state.currentPlayer, edge: edge),
          );
        }
      }

      expect(state.isFinished, isTrue);
      expect(engine.isComplete(state), isTrue);
      expect(
        _rejection(state, const DrawHEdge(playerId: 'p0', edge: HEdge(0, 0))),
        contains('round is over'),
      );
    });

    test('a rejected move changes nothing', () {
      engine.applyMove(base, const DrawHEdge(playerId: 'p1', edge: HEdge(0, 0)));
      expect(base.hEdges, isEmpty);
      expect(base.currentPlayer, 'p0');
    });
  });

  group('completing a box', () {
    late DotsAndBoxesState base;
    setUp(() => base = engine.createInitialState(_setup()));

    /// Draw three of box (0,0)'s four edges, leaving [missing] undrawn, using
    /// alternating players so the setup itself doesn't grant extra turns.
    DotsAndBoxesState threeSidesOf(BoxPos box, {required String missing}) {
      var state = base;
      if (missing != 'top') {
        state = _apply(
          state,
          DrawHEdge(playerId: state.currentPlayer, edge: box.top),
        );
      }
      if (missing != 'bottom') {
        state = _apply(
          state,
          DrawHEdge(playerId: state.currentPlayer, edge: box.bottom),
        );
      }
      if (missing != 'left') {
        state = _apply(
          state,
          DrawVEdge(playerId: state.currentPlayer, edge: box.left),
        );
      }
      if (missing != 'right') {
        state = _apply(
          state,
          DrawVEdge(playerId: state.currentPlayer, edge: box.right),
        );
      }
      return state;
    }

    test('the fourth edge claims the box for whoever drew it', () {
      const box = BoxPos(0, 0);
      final ready = threeSidesOf(box, missing: 'right');
      final drawer = ready.currentPlayer;

      final done = _apply(
        ready,
        DrawVEdge(playerId: drawer, edge: box.right),
      );

      expect(done.boxOwners['0_0'], drawer);
      expect(done.boxCountOf(drawer), 1);
    });

    test('completing a box grants another turn', () {
      const box = BoxPos(0, 0);
      final ready = threeSidesOf(box, missing: 'right');
      final drawer = ready.currentPlayer;

      final done = _apply(
        ready,
        DrawVEdge(playerId: drawer, edge: box.right),
      );

      expect(done.currentPlayer, drawer);
    });

    test('a move that completes nothing passes the turn', () {
      final mover = base.currentPlayer;
      final after = _apply(
        base,
        DrawHEdge(playerId: mover, edge: const HEdge(2, 2)),
      );
      expect(after.currentPlayer, isNot(mover));
    });

    test('one edge can complete two boxes at once', () {
      // Boxes (0,0) and (0,1) share vertical edge V(0,1). Draw every side of
      // both boxes except that shared edge, then draw it.
      var state = base;
      final movesExceptShared = <DotsAndBoxesMove>[
        const DrawHEdge(playerId: '', edge: HEdge(0, 0)),
        const DrawHEdge(playerId: '', edge: HEdge(1, 0)),
        const DrawVEdge(playerId: '', edge: VEdge(0, 0)),
        const DrawHEdge(playerId: '', edge: HEdge(0, 1)),
        const DrawHEdge(playerId: '', edge: HEdge(1, 1)),
        const DrawVEdge(playerId: '', edge: VEdge(0, 2)),
      ];
      for (final template in movesExceptShared) {
        final drawer = state.currentPlayer;
        state = _apply(
          state,
          switch (template) {
            DrawHEdge(:final edge) => DrawHEdge(playerId: drawer, edge: edge),
            DrawVEdge(:final edge) => DrawVEdge(playerId: drawer, edge: edge),
          },
        );
      }

      expect(state.boxOwners, isEmpty);
      final drawer = state.currentPlayer;
      final done = _apply(
        state,
        DrawVEdge(playerId: drawer, edge: const VEdge(0, 1)),
      );

      expect(done.boxOwners['0_0'], drawer);
      expect(done.boxOwners['0_1'], drawer);
      expect(done.boxCountOf(drawer), 2);
      // Two boxes at once still only earns one extra turn, not two.
      expect(done.currentPlayer, drawer);
    });
  });

  group('a whole game plays out', () {
    /// Every undrawn edge on the board, in a fixed order.
    List<DotsAndBoxesMove> allEdgeMoves() {
      final moves = <DotsAndBoxesMove>[];
      for (var row = 0; row < kDots; row++) {
        for (var col = 0; col < kBoxesPerSide; col++) {
          moves.add(DrawHEdge(playerId: '', edge: HEdge(row, col)));
        }
      }
      for (var row = 0; row < kBoxesPerSide; row++) {
        for (var col = 0; col < kDots; col++) {
          moves.add(DrawVEdge(playerId: '', edge: VEdge(row, col)));
        }
      }
      return moves;
    }

    test('every edge fills in, the board finishes, and boxes sum correctly', () {
      var state = engine.createInitialState(_setup(players: 3, seed: 9));
      final templates = allEdgeMoves();

      for (final template in templates) {
        final drawer = state.currentPlayer;
        state = _apply(
          state,
          switch (template) {
            DrawHEdge(:final edge) => DrawHEdge(playerId: drawer, edge: edge),
            DrawVEdge(:final edge) => DrawVEdge(playerId: drawer, edge: edge),
          },
        );
      }

      expect(state.isFinished, isTrue);
      expect(engine.isComplete(state), isTrue);

      final totalBoxes = state.playerOrder
          .map(state.boxCountOf)
          .fold<int>(0, (a, b) => a + b);
      expect(totalBoxes, kBoxesPerSide * kBoxesPerSide);
    });

    test('the player with the most boxes wins', () {
      // Built by hand, like the draw scenario below — a finished 4x4 board
      // where p0 owns three boxes and p1 owns just one.
      final allH = {
        for (var row = 0; row < kDots; row++)
          for (var col = 0; col < kBoxesPerSide; col++)
            HEdge(row, col).key: 'p0',
      };
      final allV = {
        for (var row = 0; row < kBoxesPerSide; row++)
          for (var col = 0; col < kDots; col++)
            VEdge(row, col).key: 'p0',
      };
      final state = DotsAndBoxesState(
        playerOrder: const ['p0', 'p1'],
        hEdges: allH,
        vEdges: allV,
        boxOwners: const {'0_0': 'p0', '0_1': 'p0', '1_0': 'p0', '1_1': 'p1'},
        turnIndex: 0,
        seed: 1,
      );

      expect(state.isFinished, isTrue);
      expect(engine.roundScores(state), {'p0': 3, 'p1': 1});
      expect(state.winnerId, 'p0');
    });

    test('an equal split is a draw', () {
      // A 2x2 board split exactly in half (2 boxes each) is a draw. Build a
      // tiny scenario by hand using the state directly rather than the
      // 4x4 default, to keep the assertion simple and exact.
      final twoAll = DotsAndBoxesState(
        playerOrder: const ['p0', 'p1'],
        hEdges: const {},
        vEdges: const {},
        boxOwners: const {'0_0': 'p0', '0_1': 'p0', '1_0': 'p1', '1_1': 'p1'},
        turnIndex: 0,
        seed: 1,
      );
      // Force isFinished by filling every edge as if drawn — construct a
      // full state via copyWith so `isFinished` reads true.
      final allH = {
        for (var row = 0; row < kDots; row++)
          for (var col = 0; col < kBoxesPerSide; col++)
            HEdge(row, col).key: 'p0',
      };
      final allV = {
        for (var row = 0; row < kBoxesPerSide; row++)
          for (var col = 0; col < kDots; col++)
            VEdge(row, col).key: 'p0',
      };
      final finished = twoAll.copyWith(hEdges: allH, vEdges: allV);

      expect(finished.isFinished, isTrue);
      expect(finished.winnerId, isNull);
    });
  });

  group('scoring', () {
    test('roundScores mirrors each player\'s box count', () {
      final state = DotsAndBoxesState(
        playerOrder: const ['p0', 'p1'],
        hEdges: const {},
        vEdges: const {},
        boxOwners: const {'0_0': 'p0', '0_1': 'p0', '1_0': 'p1'},
        turnIndex: 0,
        seed: 1,
      );
      final scores = engine.roundScores(state);
      expect(scores['p0'], 2);
      expect(scores['p1'], 1);
    });

    test('an unstarted round scores nobody anything', () {
      final state = engine.createInitialState(_setup());
      final scores = engine.roundScores(state);
      expect(scores.values.every((v) => v == 0), isTrue);
    });
  });

  group('rule #4 — who may send what', () {
    test('every move belongs to the person named in it', () {
      final state = engine.createInitialState(_setup());
      expect(
        engine.authorityOf(
          state,
          const DrawHEdge(playerId: 'p1', edge: HEdge(0, 0)),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
      expect(
        engine.authorityOf(
          state,
          const DrawVEdge(playerId: 'p0', edge: VEdge(0, 0)),
        ),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p0'),
      );
    });
  });

  group('rule #3 — the view', () {
    test('the whole board is public, because the board is face up', () {
      final state = engine.createInitialState(_setup());
      final after = _apply(
        state,
        const DrawHEdge(playerId: 'p0', edge: HEdge(0, 0)),
      );
      final view = engine.viewFor(after, 'p1');
      expect(view.hEdges, after.hEdges);
      expect(view.boxCounts, {'p0': 0, 'p1': 0});
    });

    test('yourTurn reflects whose turn it actually is', () {
      final state = engine.createInitialState(_setup());
      expect(engine.viewFor(state, 'p0').yourTurn, isTrue);
      expect(engine.viewFor(state, 'p1').yourTurn, isFalse);
    });
  });

  group('the wire format', () {
    test('every move survives a round trip', () {
      final moves = <DotsAndBoxesMove>[
        const DrawHEdge(playerId: 'p0', edge: HEdge(1, 2)),
        const DrawVEdge(playerId: 'p1', edge: VEdge(2, 3)),
      ];
      for (final move in moves) {
        final back = engine.moveFromJson(engine.moveToJson(move));
        expect(engine.moveToJson(back), engine.moveToJson(move));
      }
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'diagonal'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip', () {
      final state = engine.createInitialState(_setup());
      final after = _apply(
        state,
        const DrawHEdge(playerId: 'p0', edge: HEdge(0, 0)),
      );
      final view = engine.viewFor(after, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.hEdges, view.hEdges);
      expect(back.vEdges, view.vEdges);
      expect(back.boxOwners, view.boxOwners);
      expect(back.currentPlayer, view.currentPlayer);
      expect(back.yourTurn, view.yourTurn);
      expect(back.boxCounts, view.boxCounts);
      expect(back.isFinished, view.isFinished);
      expect(back.winnerId, view.winnerId);
    });
  });
}
