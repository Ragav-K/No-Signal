import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/connect_four/connect_four_engine.dart';
import 'package:no_signal/games/connect_four/connect_four_state.dart';

const engine = ConnectFourEngine();

List<Player> _players(int n) => [
  for (var i = 0; i < n; i++) Player(id: 'p$i', name: 'Player $i'),
];

GameSetup _setup({int players = 2, int seed = 1}) =>
    GameSetup(players: _players(players), seed: seed);

ConnectFourState _apply(ConnectFourState state, ConnectFourMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

String _rejection(ConnectFourState state, ConnectFourMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted() => fail('Move was expected to be rejected but went through'),
    MoveRejected(:final reason) => reason,
  };
}

/// Drop into [col] for whoever's turn it currently is.
ConnectFourState _dropInto(ConnectFourState state, int col) =>
    _apply(state, DropDisc(playerId: state.currentPlayer, column: col));

/// Put specific discs on the board directly, bypassing turn order.
///
/// Connect Four is all about the shape on the board, and hunting for a
/// sequence of alternating legal drops that happens to produce "three
/// diagonal reds with a fourth about to land" tests the search, not the
/// rule — same reasoning as Ludo's `_withTokens`.
ConnectFourState _withCells(
  ConnectFourState state,
  Map<(int, int), ConnectFourDisc> discs, {
  int? turnIndex,
}) {
  final cells = [...state.cells];
  for (final entry in discs.entries) {
    final (col, row) = entry.key;
    cells[col * kRows + row] = entry.value;
  }
  return state.copyWith(cells: cells, turnIndex: turnIndex);
}

void main() {
  group('the board at the start', () {
    test('the grid is empty', () {
      final state = engine.createInitialState(_setup());
      for (var col = 0; col < kColumns; col++) {
        for (var row = 0; row < kRows; row++) {
          expect(state.cellAt(col, row), isNull);
        }
      }
    });

    test('the first two seats get red and yellow', () {
      final state = engine.createInitialState(_setup());
      expect(state.colourOf('p0'), ConnectFourDisc.red);
      expect(state.colourOf('p1'), ConnectFourDisc.yellow);
      expect(state.currentPlayer, 'p0');
    });

    test('refuses anything but exactly two players', () {
      expect(
        () => engine.createInitialState(_setup(players: 1)),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(_setup(players: 3)),
        throwsArgumentError,
      );
    });
  });

  group('dropping discs', () {
    late ConnectFourState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('a disc falls to the bottom of an empty column', () {
      final state = _dropInto(base, 3);
      expect(state.cellAt(3, 0), ConnectFourDisc.red);
    });

    test('the next disc in the same column stacks on top', () {
      var state = _dropInto(base, 3);
      state = _dropInto(state, 3);
      expect(state.cellAt(3, 0), ConnectFourDisc.red);
      expect(state.cellAt(3, 1), ConnectFourDisc.yellow);
    });

    test('turns alternate after a plain drop', () {
      final state = _dropInto(base, 0);
      expect(state.currentPlayer, 'p1');
    });
  });

  group('illegal moves are refused, not thrown', () {
    late ConnectFourState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('dropping out of turn', () {
      expect(
        _rejection(base, const DropDisc(playerId: 'p1', column: 0)),
        contains('Not your turn'),
      );
    });

    test('dropping into a column that does not exist', () {
      expect(
        _rejection(base, const DropDisc(playerId: 'p0', column: 9)),
        contains('no column 9'),
      );
    });

    test('dropping into a full column', () {
      var state = base;
      for (var i = 0; i < kRows; i++) {
        state = _dropInto(state, 2);
      }
      expect(
        _rejection(state, DropDisc(playerId: state.currentPlayer, column: 2)),
        contains('full'),
      );
    });

    test('dropping after the game is over', () {
      // p0 wins straight up column 0.
      var state = base;
      for (var i = 0; i < 3; i++) {
        state = _dropInto(state, 0); // p0
        state = _dropInto(state, 1); // p1
      }
      state = _dropInto(state, 0); // p0 completes the vertical four
      expect(state.winnerId, 'p0');

      expect(
        _rejection(state, const DropDisc(playerId: 'p1', column: 2)),
        contains('round is over'),
      );
    });

    test('a rejected move changes nothing', () {
      engine.applyMove(base, const DropDisc(playerId: 'p1', column: 0));
      expect(base.cells.every((c) => c == null), isTrue);
      expect(base.currentPlayer, 'p0');
    });
  });

  group('winning', () {
    late ConnectFourState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('four vertical in a row wins', () {
      var state = base;
      for (var i = 0; i < 3; i++) {
        state = _dropInto(state, 0); // p0
        state = _dropInto(state, 1); // p1
      }
      state = _dropInto(state, 0); // p0's fourth in column 0
      expect(state.winnerId, 'p0');
      expect(engine.isComplete(state), isTrue);
      expect(state.winningLine, hasLength(4));
      for (final (col, row) in state.winningLine) {
        expect(col, 0);
        expect(row, inInclusiveRange(0, 3));
      }
    });

    test('four horizontal in a row wins', () {
      // p0 drops in columns 0,1,2,3 on the bottom row; p1 drops elsewhere
      // each time so they never block.
      var state = base;
      state = _dropInto(state, 0); // p0
      state = _dropInto(state, 0); // p1
      state = _dropInto(state, 1); // p0
      state = _dropInto(state, 1); // p1
      state = _dropInto(state, 2); // p0
      state = _dropInto(state, 2); // p1
      state = _dropInto(state, 3); // p0 completes 0,1,2,3 on row 0

      expect(state.winnerId, 'p0');
      expect(
        state.winningLine.toSet(),
        {(0, 0), (1, 0), (2, 0), (3, 0)},
      );
    });

    test('four diagonal (rising) in a row wins', () {
      // Three reds already staircased up-right; p0 drops the fourth at the
      // top, landing on (3,3).
      var state = _withCells(base, {
        (0, 0): ConnectFourDisc.red,
        (1, 0): ConnectFourDisc.yellow,
        (1, 1): ConnectFourDisc.red,
        (2, 0): ConnectFourDisc.yellow,
        (2, 1): ConnectFourDisc.yellow,
        (2, 2): ConnectFourDisc.red,
        (3, 0): ConnectFourDisc.yellow,
        (3, 1): ConnectFourDisc.yellow,
        (3, 2): ConnectFourDisc.yellow,
      }, turnIndex: 0);

      state = _dropInto(state, 3); // p0 lands on (3,3), completing the rise.

      expect(state.winnerId, 'p0');
      expect(
        state.winningLine.toSet(),
        {(0, 0), (1, 1), (2, 2), (3, 3)},
      );
    });

    test('four diagonal (falling) in a row wins', () {
      // Three reds staircased up-left; p0 drops the fourth at (0,3).
      var state = _withCells(base, {
        (3, 0): ConnectFourDisc.red,
        (2, 0): ConnectFourDisc.yellow,
        (2, 1): ConnectFourDisc.red,
        (1, 0): ConnectFourDisc.yellow,
        (1, 1): ConnectFourDisc.yellow,
        (1, 2): ConnectFourDisc.red,
        (0, 0): ConnectFourDisc.yellow,
        (0, 1): ConnectFourDisc.yellow,
        (0, 2): ConnectFourDisc.yellow,
      }, turnIndex: 0);

      state = _dropInto(state, 0); // p0 lands on (0,3).

      expect(state.winnerId, 'p0');
      expect(
        state.winningLine.toSet(),
        {(3, 0), (2, 1), (1, 2), (0, 3)},
      );
    });

    test('a near miss of three does not win', () {
      var state = _withCells(base, {
        (0, 0): ConnectFourDisc.red,
        (1, 0): ConnectFourDisc.red,
        (2, 0): ConnectFourDisc.red,
      }, turnIndex: 1);

      state = _dropInto(state, 5); // p1 drops somewhere irrelevant.

      expect(state.winnerId, isNull);
      expect(state.isFinished, isFalse);
    });
  });

  group('draws', () {
    /// A hand-checked fill pattern with no four-in-a-row in any direction.
    ///
    /// Columns come in pairs that share a starting colour (0&1, 2&3, 4&5,
    /// then 6 alone), and each column alternates colour row by row. That
    /// caps every horizontal run at two and every column at one-alternating,
    /// and — checked by hand — every diagonal run at three.
    ConnectFourDisc colourFor(int col, int row) {
      final baseIsRed = (col ~/ 2).isEven;
      final isRed = row.isEven ? baseIsRed : !baseIsRed;
      return isRed ? ConnectFourDisc.red : ConnectFourDisc.yellow;
    }

    test('a full board with no line of four is a draw', () {
      final base = engine.createInitialState(_setup());
      final discs = <(int, int), ConnectFourDisc>{
        for (var col = 0; col < kColumns; col++)
          for (var row = 0; row < kRows; row++)
            (col, row): colourFor(col, row),
      };

      // Leave the very last cell empty, then drop into it to trigger the
      // completion check exactly the way `applyMove` would in a real game.
      const last = (kColumns - 1, kRows - 1);
      final withoutLast = {...discs}..remove(last);
      final wantedColour = discs[last]!;
      var state = _withCells(
        base,
        withoutLast,
        turnIndex: wantedColour == ConnectFourDisc.red ? 0 : 1,
      );

      state = _dropInto(state, last.$1);

      expect(state.isDraw, isTrue);
      expect(state.winnerId, isNull);
      expect(state.cells.every((c) => c != null), isTrue);
      expect(engine.isComplete(state), isTrue);
    });
  });

  group('scoring', () {
    late ConnectFourState base;
    setUp(() => base = engine.createInitialState(_setup()));

    test('the winner scores 4, the loser 0', () {
      var state = base;
      for (var i = 0; i < 3; i++) {
        state = _dropInto(state, 0); // p0
        state = _dropInto(state, 1); // p1
      }
      state = _dropInto(state, 0); // p0 wins vertically

      final scores = engine.roundScores(state);
      expect(scores['p0'], 4);
      expect(scores['p1'], 0);
    });

    test('an unfinished round scores nobody anything', () {
      expect(engine.roundScores(base).values.every((v) => v == 0), isTrue);
    });
  });

  group('rule #4 — who may send what', () {
    test('a drop belongs to the player named in it', () {
      final base = engine.createInitialState(_setup());
      expect(
        engine.authorityOf(base, const DropDisc(playerId: 'p1', column: 0)),
        isA<AuthoredBy>().having((a) => a.playerId, 'playerId', 'p1'),
      );
    });
  });

  group('rule #3 — the view', () {
    test('the whole board is public, because Connect Four is face up', () {
      final base = engine.createInitialState(_setup());
      final state = _dropInto(base, 3);
      final view = engine.viewFor(state, 'p1');
      for (var col = 0; col < kColumns; col++) {
        for (var row = 0; row < kRows; row++) {
          expect(view.cellAt(col, row), state.cellAt(col, row));
        }
      }
    });

    test('yourTurn and yourColour are per-viewer', () {
      final base = engine.createInitialState(_setup());
      expect(engine.viewFor(base, 'p0').yourTurn, isTrue);
      expect(engine.viewFor(base, 'p1').yourTurn, isFalse);
      expect(engine.viewFor(base, 'p0').yourColour, ConnectFourDisc.red);
      expect(engine.viewFor(base, 'p1').yourColour, ConnectFourDisc.yellow);
    });
  });

  group('the wire format', () {
    test('a move survives a round trip', () {
      const move = DropDisc(playerId: 'p0', column: 4);
      final back = engine.moveFromJson(engine.moveToJson(move));
      expect(engine.moveToJson(back), engine.moveToJson(move));
    });

    test('an unknown move type is an ArgumentError', () {
      expect(
        () => engine.moveFromJson({'type': 'flingDisc'}),
        throwsArgumentError,
      );
    });

    test('a view survives a round trip', () {
      final base = engine.createInitialState(_setup());
      final state = _dropInto(base, 3);
      final view = engine.viewFor(state, 'p1');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.cells, view.cells);
      expect(back.colours, view.colours);
      expect(back.currentPlayer, view.currentPlayer);
      expect(back.yourColour, view.yourColour);
      expect(back.winnerId, view.winnerId);
      expect(back.isDraw, view.isDraw);
    });
  });
}
