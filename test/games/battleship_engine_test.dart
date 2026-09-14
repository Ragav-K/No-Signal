import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/core/game_engine.dart';
import 'package:no_signal/core/game_setup.dart';
import 'package:no_signal/core/player.dart';
import 'package:no_signal/games/battleship/battleship_engine.dart';
import 'package:no_signal/games/battleship/battleship_state.dart';

const engine = BattleshipEngine();

List<Player> _players() => const [
  Player(id: 'p0', name: 'Player 0'),
  Player(id: 'p1', name: 'Player 1'),
];

GameSetup _setup({int seed = 1}) => GameSetup(players: _players(), seed: seed);

BattleshipState _apply(BattleshipState state, BattleshipMove move) {
  final outcome = engine.applyMove(state, move);
  return switch (outcome) {
    MoveAccepted(:final state) => state,
    MoveRejected(:final reason) => fail('Move unexpectedly rejected: $reason'),
  };
}

/// Places a player's entire fleet along row `rowOffset + shipIndex`, left to
/// right, starting at column 0. With five ships of length <= 5 on a 10-wide
/// board this never runs off the edge or overlaps.
BattleshipState _placeDefaultFleet(
  BattleshipState state,
  PlayerId playerId, {
  int rowOffset = 0,
}) {
  var s = state;
  for (var i = 0; i < kBattleshipFleetLengths.length; i++) {
    s = _apply(
      s,
      PlaceShip(
        playerId: playerId,
        shipIndex: i,
        start: Cell(rowOffset + i, 0),
        orientation: ShipOrientation.horizontal,
      ),
    );
  }
  return s;
}

BattleshipState _bothFleetsPlaced() {
  var s = engine.createInitialState(_setup());
  s = _placeDefaultFleet(s, 'p0', rowOffset: 0);
  s = _placeDefaultFleet(s, 'p1', rowOffset: 5);
  return s;
}

void main() {
  group('setup', () {
    test('needs exactly two players', () {
      expect(
        () => engine.createInitialState(
          GameSetup(players: [_players().first], seed: 1),
        ),
        throwsArgumentError,
      );
      expect(
        () => engine.createInitialState(
          GameSetup(players: [..._players(), const Player(id: 'p2', name: 'X')], seed: 1),
        ),
        throwsArgumentError,
      );
      expect(() => engine.createInitialState(_setup()), returnsNormally);
    });

    test('starts in the placing phase with empty boards', () {
      final s = engine.createInitialState(_setup());
      expect(s.phase, BattleshipPhase.placing);
      expect(s.boards['p0']!.ships, isEmpty);
      expect(s.boards['p1']!.ships, isEmpty);
    });
  });

  group('ship placement', () {
    test('a valid placement is accepted', () {
      final s = engine.createInitialState(_setup());
      final out = engine.applyMove(
        s,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0,
          start: Cell(0, 0),
          orientation: ShipOrientation.horizontal,
        ),
      );
      expect(out, isA<MoveAccepted<BattleshipState>>());
    });

    test('a ship that runs off the board is rejected', () {
      final s = engine.createInitialState(_setup());
      final out = engine.applyMove(
        s,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0, // length 5
          start: Cell(0, 8),
          orientation: ShipOrientation.horizontal,
        ),
      );
      expect(out, isA<MoveRejected<BattleshipState>>());
    });

    test('a vertical ship that runs off the bottom is rejected', () {
      final s = engine.createInitialState(_setup());
      final out = engine.applyMove(
        s,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0,
          start: Cell(8, 0),
          orientation: ShipOrientation.vertical,
        ),
      );
      expect(out, isA<MoveRejected<BattleshipState>>());
    });

    test('overlapping an already-placed ship is rejected', () {
      var s = engine.createInitialState(_setup());
      s = _apply(
        s,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0,
          start: Cell(0, 0),
          orientation: ShipOrientation.horizontal,
        ),
      );
      final out = engine.applyMove(
        s,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 1,
          start: Cell(0, 2),
          orientation: ShipOrientation.horizontal,
        ),
      );
      expect(out, isA<MoveRejected<BattleshipState>>());
    });

    test('placing the same ship index twice is rejected', () {
      var s = engine.createInitialState(_setup());
      s = _apply(
        s,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0,
          start: Cell(0, 0),
          orientation: ShipOrientation.horizontal,
        ),
      );
      final out = engine.applyMove(
        s,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0,
          start: Cell(5, 0),
          orientation: ShipOrientation.horizontal,
        ),
      );
      expect(out, isA<MoveRejected<BattleshipState>>());
    });

    test('placing after firing has started is rejected', () {
      var s = _bothFleetsPlaced();
      expect(s.phase, BattleshipPhase.firing);
      final out = engine.applyMove(
        s,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0,
          start: Cell(0, 0),
          orientation: ShipOrientation.horizontal,
        ),
      );
      expect(out, isA<MoveRejected<BattleshipState>>());
    });

    test('phase moves to firing only once both players have placed', () {
      var s = engine.createInitialState(_setup());
      s = _placeDefaultFleet(s, 'p0', rowOffset: 0);
      expect(s.phase, BattleshipPhase.placing);
      s = _placeDefaultFleet(s, 'p1', rowOffset: 5);
      expect(s.phase, BattleshipPhase.firing);
    });
  });

  group('firing', () {
    test('cannot fire before both fleets are placed', () {
      var s = engine.createInitialState(_setup());
      s = _placeDefaultFleet(s, 'p0', rowOffset: 0);
      final out = engine.applyMove(
        s,
        const Fire(playerId: 'p0', cell: Cell(5, 0)),
      );
      expect(out, isA<MoveRejected<BattleshipState>>());
    });

    test('the first player to place fires first', () {
      final s = _bothFleetsPlaced();
      expect(s.currentTurn, 'p0');
    });

    test('firing out of turn is rejected', () {
      final s = _bothFleetsPlaced();
      final out = engine.applyMove(
        s,
        const Fire(playerId: 'p1', cell: Cell(0, 0)),
      );
      expect(out, isA<MoveRejected<BattleshipState>>());
    });

    test('firing at the same cell twice is rejected', () {
      var s = _bothFleetsPlaced();
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(9, 9)));
      // Turn passed to p1; fire back at p0 elsewhere, then p0 repeats a cell.
      s = _apply(s, const Fire(playerId: 'p1', cell: Cell(9, 9)));
      final out = engine.applyMove(
        s,
        const Fire(playerId: 'p0', cell: Cell(9, 9)),
      );
      expect(out, isA<MoveRejected<BattleshipState>>());
    });

    test('turn passes to the other player after a shot', () {
      var s = _bothFleetsPlaced();
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(9, 9)));
      expect(s.currentTurn, 'p1');
    });

    test('a shot on empty water is a miss', () {
      var s = _bothFleetsPlaced();
      // p1's fleet is on rows 5-9; row 9 col 9 is p1's destroyer (length 2,
      // cols 0-1), so col 9 on row 9 is empty water.
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(9, 9)));
      expect(s.lastShotHit, isFalse);
      expect(s.boards['p1']!.shotsAgainst, contains(const Cell(9, 9)));
    });

    test('a shot on a ship cell is a hit', () {
      var s = _bothFleetsPlaced();
      // p1's carrier (shipIndex 0, length 5) occupies row 5, cols 0-4.
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(5, 0)));
      expect(s.lastShotHit, isTrue);
      expect(s.lastShotSunkShipIndex, isNull);
    });

    test('sinking every cell of a ship reports it sunk', () {
      var s = _bothFleetsPlaced();
      // p1's destroyer (shipIndex 4, length 2) is row 9, cols 0-1.
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(9, 0)));
      s = _apply(s, const Fire(playerId: 'p1', cell: Cell(0, 9))); // miss, pass turn
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(9, 1)));

      expect(s.lastShotHit, isTrue);
      expect(s.lastShotSunkShipIndex, 4);
      expect(s.boards['p1']!.isSunk(s.boards['p1']!.ships[4]), isTrue);
    });

    test('sinking the whole enemy fleet ends the round with a winner', () {
      var s = engine.createInitialState(_setup());
      s = _placeDefaultFleet(s, 'p0', rowOffset: 0);
      s = _placeDefaultFleet(s, 'p1', rowOffset: 5);

      // Sink every one of p1's ships (rows 5-9, cols matching ship length),
      // alternating a harmless p1 shot in between to respect turn order.
      var col = 0;
      for (var shipIndex = 0; shipIndex < kBattleshipFleetLengths.length; shipIndex++) {
        final row = 5 + shipIndex;
        final length = kBattleshipFleetLengths[shipIndex];
        for (var c = 0; c < length; c++) {
          s = _apply(s, Fire(playerId: 'p0', cell: Cell(row, c)));
          if (s.phase == BattleshipPhase.finished) break;
          s = _apply(s, Fire(playerId: 'p1', cell: Cell(col ~/ 10, col % 10))); // p1's harmless shot
          col++;
        }
      }

      expect(s.phase, BattleshipPhase.finished);
      expect(s.winner, 'p0');
      expect(engine.isComplete(s), isTrue);
    });
  });

  group('scoring', () {
    test('no score before the round is over', () {
      expect(engine.roundScores(_bothFleetsPlaced()), isEmpty);
    });

    test('the winner gets the win bonus plus a point per enemy ship sunk', () {
      var s = engine.createInitialState(_setup());
      s = _placeDefaultFleet(s, 'p0', rowOffset: 0);
      s = _placeDefaultFleet(s, 'p1', rowOffset: 5);

      var col = 0;
      for (var shipIndex = 0; shipIndex < kBattleshipFleetLengths.length; shipIndex++) {
        final row = 5 + shipIndex;
        final length = kBattleshipFleetLengths[shipIndex];
        for (var c = 0; c < length; c++) {
          s = _apply(s, Fire(playerId: 'p0', cell: Cell(row, c)));
          if (s.phase == BattleshipPhase.finished) break;
          s = _apply(s, Fire(playerId: 'p1', cell: Cell(col ~/ 10, col % 10)));
          col++;
        }
      }

      final scores = engine.roundScores(s);
      final expectedWinner =
          BattleshipEngine.kWinBonus +
          kBattleshipFleetLengths.length * BattleshipEngine.kPerShipSunk;
      expect(scores['p0'], expectedWinner);
    });
  });

  group('per-player views (architecture rule #3)', () {
    test('your own view shows all of your own ships', () {
      final s = _bothFleetsPlaced();
      final view = engine.viewFor(s, 'p0');
      expect(view.yourShips.length, kBattleshipFleetLengths.length);
      expect(view.yourShips.map((sh) => sh.cells).expand((c) => c), isNotEmpty);
    });

    test(
      "the opponent's view never reveals unhit ship cells of the enemy fleet",
      () {
        var s = _bothFleetsPlaced();
        // Fire exactly one shot from p0 at p1 — a hit on p1's carrier.
        s = _apply(s, const Fire(playerId: 'p0', cell: Cell(5, 0)));

        final viewOfP0 = engine.viewFor(s, 'p0');

        // Every one of p1's real ship cells, whether hit or not.
        final p1AllShipCells = {
          for (final ship in s.boards['p1']!.ships) ...ship.cells,
        };
        // The one cell p0 actually fired at and hit.
        const hitCell = Cell(5, 0);
        final p1UnhitShipCells = p1AllShipCells.difference({hitCell});

        // p0's tracking grid must only ever contain cells p0 fired at.
        expect(viewOfP0.shotsYouMade.keys, {hitCell});
        expect(viewOfP0.shotsYouMade[hitCell], ShotResult.hit);

        // None of p1's un-fired-at ship cells appear anywhere in p0's view:
        // not in the tracking grid, and — separately — p0's own "yourShips"
        // must not somehow contain the opponent's ships either.
        for (final cell in p1UnhitShipCells) {
          expect(viewOfP0.shotsYouMade.containsKey(cell), isFalse);
        }
        expect(
          viewOfP0.yourShips.any((ship) => p1AllShipCells.containsAll(ship.cells)),
          isFalse,
          reason: "p0's view must not carry p1's ships under any field",
        );
      },
    );

    test('a miss is distinguishable from an unfired cell, without leaking hits', () {
      var s = _bothFleetsPlaced();
      // Row 9 col 9 is empty water on p1's board (destroyer is cols 0-1).
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(9, 9)));

      final view = engine.viewFor(s, 'p0');
      expect(view.shotsYouMade[const Cell(9, 9)], ShotResult.miss);
      expect(view.shotsYouMade[const Cell(0, 0)], isNull);
    });

    test('a fully sunk ship is reported as sunk, not merely hit', () {
      var s = _bothFleetsPlaced();
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(9, 0)));
      s = _apply(s, const Fire(playerId: 'p1', cell: Cell(0, 9)));
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(9, 1)));

      final view = engine.viewFor(s, 'p0');
      expect(view.shotsYouMade[const Cell(9, 0)], ShotResult.sunk);
      expect(view.shotsYouMade[const Cell(9, 1)], ShotResult.sunk);
    });

    test('only the firing player sees the outcome of their own shot mid-round', () {
      var s = _bothFleetsPlaced();
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(5, 0)));

      final shooterView = engine.viewFor(s, 'p0');
      final otherView = engine.viewFor(s, 'p1');

      expect(shooterView.lastShot, const Cell(5, 0));
      expect(shooterView.lastShotHit, isTrue);
      expect(otherView.lastShot, isNull, reason: 'not their handover yet');
    });

    test('the result view tells both players the same winner', () {
      var s = engine.createInitialState(_setup());
      s = _placeDefaultFleet(s, 'p0', rowOffset: 0);
      s = _placeDefaultFleet(s, 'p1', rowOffset: 5);

      var col = 0;
      for (var shipIndex = 0; shipIndex < kBattleshipFleetLengths.length; shipIndex++) {
        final row = 5 + shipIndex;
        final length = kBattleshipFleetLengths[shipIndex];
        for (var c = 0; c < length; c++) {
          s = _apply(s, Fire(playerId: 'p0', cell: Cell(row, c)));
          if (s.phase == BattleshipPhase.finished) break;
          s = _apply(s, Fire(playerId: 'p1', cell: Cell(col ~/ 10, col % 10)));
          col++;
        }
      }

      expect(engine.viewFor(s, 'p0').winner, 'p0');
      expect(engine.viewFor(s, 'p1').winner, 'p0');
      expect(engine.viewFor(s, 'p0').youWon, isTrue);
      expect(engine.viewFor(s, 'p1').youWon, isFalse);
    });
  });

  group('purity', () {
    test('applyMove does not mutate the state it was given', () {
      final original = engine.createInitialState(_setup());
      engine.applyMove(
        original,
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0,
          start: Cell(0, 0),
          orientation: ShipOrientation.horizontal,
        ),
      );
      expect(original.boards['p0']!.ships, isEmpty);
    });

    test('a rejected move changes nothing', () {
      final s = _bothFleetsPlaced();
      final outcome = engine.applyMove(
        s,
        const Fire(playerId: 'p1', cell: Cell(0, 0)),
      );
      expect(outcome, isA<MoveRejected<BattleshipState>>());
      expect(s.currentTurn, 'p0');
    });
  });

  group('serialisation (needed in Step 8)', () {
    test('moves survive a JSON round trip', () {
      final moves = <BattleshipMove>[
        const PlaceShip(
          playerId: 'p0',
          shipIndex: 0,
          start: Cell(2, 3),
          orientation: ShipOrientation.vertical,
        ),
        const Fire(playerId: 'p1', cell: Cell(4, 5)),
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

    test('a view round-trips, including a non-empty tracking grid', () {
      var s = _bothFleetsPlaced();
      s = _apply(s, const Fire(playerId: 'p0', cell: Cell(5, 0)));

      final view = engine.viewFor(s, 'p0');
      final back = engine.viewFromJson(engine.viewToJson(view));

      expect(back.yourShips.length, view.yourShips.length);
      expect(back.shotsYouMade, view.shotsYouMade);
      expect(back.lastShot, view.lastShot);
      expect(back.lastShotHit, view.lastShotHit);
    });
  });
}
