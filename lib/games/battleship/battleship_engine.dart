// PURE DART. No Flutter imports.
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'battleship_state.dart';

/// The rules of Battleship.
///
/// Exactly two players, each with a private 10x10 grid. Round runs
/// placing -> firing -> finished. The interesting architectural work is all
/// in [viewFor]: it is the one place in the whole engine allowed to look at
/// an *opponent's* ship cells, and it deliberately throws almost everything
/// it sees away before handing a view back.
class BattleshipEngine
    implements GameEngine<BattleshipState, BattleshipMove, BattleshipView> {
  const BattleshipEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 2;

  /// Flat bonus for sinking the whole enemy fleet.
  static const kWinBonus = 5;

  /// One point per enemy ship the winner sank. Rewards a decisive, fast
  /// victory (sink all five for +5 fleet points on top of the win bonus)
  /// over a narrow one, without punishing the loser further — the loser's
  /// score for the round is simply whatever ships of *theirs* survived,
  /// which is zero once all five are down. A consolation point per ship the
  /// loser managed to sink before losing keeps a strong second half from
  /// walking away with literally nothing.
  static const kPerShipSunk = 1;

  @override
  BattleshipState createInitialState(GameSetup setup) {
    if (setup.playerCount != 2) {
      throw ArgumentError(
        'Battleship needs exactly 2 players, got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();
    return BattleshipState(
      playerOrder: order,
      boards: {for (final id in order) id: const BoardState()},
      phase: BattleshipPhase.placing,
      currentTurn: order.first,
    );
  }

  @override
  MoveOutcome<BattleshipState> applyMove(
    BattleshipState state,
    BattleshipMove move,
  ) {
    switch (move) {
      case PlaceShip(
        :final playerId,
        :final shipIndex,
        :final start,
        :final orientation,
      ):
        return _placeShip(state, playerId, shipIndex, start, orientation);

      case Fire(:final playerId, :final cell):
        return _fire(state, playerId, cell);
    }
  }

  MoveOutcome<BattleshipState> _placeShip(
    BattleshipState state,
    PlayerId playerId,
    int shipIndex,
    Cell start,
    ShipOrientation orientation,
  ) {
    if (state.phase != BattleshipPhase.placing) {
      return const MoveRejected('Ships can only be placed before firing');
    }
    if (!state.boards.containsKey(playerId)) {
      return const MoveRejected('Unknown player');
    }
    if (shipIndex < 0 || shipIndex >= kBattleshipFleetLengths.length) {
      return const MoveRejected('No such ship in the fleet');
    }

    final board = state.boards[playerId]!;
    if (board.ships.any((s) => s.shipIndex == shipIndex)) {
      return const MoveRejected('That ship is already placed');
    }

    final ship = PlacedShip(
      shipIndex: shipIndex,
      start: start,
      orientation: orientation,
    );
    if (!ship.inBounds) {
      return const MoveRejected('Ship would fall off the board');
    }
    if (board.ships.any((existing) => existing.overlaps(ship))) {
      return const MoveRejected('Ship overlaps one already placed');
    }

    final newBoard = board.copyWith(ships: [...board.ships, ship]);
    final newBoards = {...state.boards, playerId: newBoard};
    final allPlaced = newBoards.values.every((b) => b.fleetComplete);

    return MoveAccepted(
      state.copyWith(
        boards: newBoards,
        phase: allPlaced ? BattleshipPhase.firing : state.phase,
      ),
    );
  }

  MoveOutcome<BattleshipState> _fire(
    BattleshipState state,
    PlayerId playerId,
    Cell cell,
  ) {
    if (state.phase != BattleshipPhase.firing) {
      return const MoveRejected(
        'Firing has not started yet — both fleets must be placed first',
      );
    }
    if (playerId != state.currentTurn) {
      return const MoveRejected("It is not your turn to fire");
    }
    if (!cell.inBounds) {
      return const MoveRejected('That cell is off the board');
    }

    final targetId = state.opponentOf(playerId);
    final targetBoard = state.boards[targetId]!;
    if (targetBoard.shotsAgainst.contains(cell)) {
      return const MoveRejected('You have already fired at that cell');
    }

    final newShots = {...targetBoard.shotsAgainst, cell};
    final newTargetBoard = targetBoard.copyWith(shotsAgainst: newShots);
    final newBoards = {...state.boards, targetId: newTargetBoard};

    final hit = newTargetBoard.isHit(cell);
    final hitShip = hit ? newTargetBoard.shipAt(cell) : null;
    final justSunk = hitShip != null && newTargetBoard.isSunk(hitShip);

    final fleetDestroyed = newTargetBoard.allSunk;

    return MoveAccepted(
      state.copyWith(
        boards: newBoards,
        phase: fleetDestroyed ? BattleshipPhase.finished : state.phase,
        currentTurn: fleetDestroyed ? state.currentTurn : targetId,
        lastShot: cell,
        lastShotBy: playerId,
        lastShotHit: hit,
        lastShotSunkShipIndex: justSunk ? hitShip.shipIndex : null,
        winner: fleetDestroyed ? playerId : null,
      ),
    );
  }

  @override
  BattleshipView viewFor(BattleshipState state, PlayerId viewer) {
    final opponentId = state.opponentOf(viewer);
    final yourBoard = state.boards[viewer]!;
    final opponentBoard = state.boards[opponentId]!;

    // The tracking grid: for every cell *you* have fired at (which is
    // exactly `opponentBoard.shotsAgainst`, since only you can fire at your
    // opponent's board — this is the same set from the other side), work out
    // hit/miss/sunk from public information only: whether that cell holds a
    // ship, and whether that ship's every cell has since been hit. Nothing
    // about the *un-hit* cells of the opponent's ships ever appears here.
    final shotsYouMade = <Cell, ShotResult>{};
    for (final cell in opponentBoard.shotsAgainst) {
      if (!opponentBoard.isHit(cell)) {
        shotsYouMade[cell] = ShotResult.miss;
        continue;
      }
      final ship = opponentBoard.shipAt(cell);
      shotsYouMade[cell] = (ship != null && opponentBoard.isSunk(ship))
          ? ShotResult.sunk
          : ShotResult.hit;
    }

    final isResult = state.phase == BattleshipPhase.finished;
    final lastShotForYou = _lastShotVisibleTo(state, viewer);

    return BattleshipView(
      phase: state.phase,
      currentTurn: state.currentTurn,
      isYourTurn:
          state.phase == BattleshipPhase.firing &&
          state.currentTurn == viewer,
      youHavePlaced: yourBoard.fleetComplete,
      opponentHasPlaced: opponentBoard.fleetComplete,
      yourShips: yourBoard.ships,
      shotsAgainstYou: yourBoard.shotsAgainst,
      shotsYouMade: shotsYouMade,
      lastShot: lastShotForYou ? state.lastShot : null,
      lastShotBy: lastShotForYou ? state.lastShotBy : null,
      lastShotHit: lastShotForYou ? state.lastShotHit : null,
      lastShotSunkShipName: lastShotForYou && state.lastShotSunkShipIndex != null
          ? kBattleshipFleetNames[state.lastShotSunkShipIndex!]
          : null,
      winner: isResult ? state.winner : null,
      youWon: isResult ? state.winner == viewer : null,
    );
  }

  /// The last shot is only echoed back to whoever fired it (or to both once
  /// the round is over, when the result screen replays it for everyone) —
  /// otherwise it would leak into the next handover before the phone has
  /// actually changed hands.
  bool _lastShotVisibleTo(BattleshipState state, PlayerId viewer) {
    if (state.lastShot == null) return false;
    return state.phase == BattleshipPhase.finished ||
        state.lastShotBy == viewer;
  }

  @override
  bool isComplete(BattleshipState state) =>
      state.phase == BattleshipPhase.finished;

  @override
  Map<PlayerId, int> roundScores(BattleshipState state) {
    if (!isComplete(state)) return const {};

    final winnerId = state.winner!;
    final loserId = state.opponentOf(winnerId);
    final winnerBoard = state.boards[winnerId]!;
    final loserBoard = state.boards[loserId]!;

    // The winner's sunk-ship count against the loser's fleet — every ship in
    // the loser's fleet, since the loser lost by having all of them sunk.
    final enemyShipsSunk = loserBoard.sunkShips.length;
    final winnerScore = kWinBonus + enemyShipsSunk * kPerShipSunk;

    // Consolation points for the loser: however many of the *winner's* ships
    // they managed to sink before losing the round.
    final loserScore = winnerBoard.sunkShips.length * kPerShipSunk;

    return {
      winnerId: winnerScore,
      if (loserScore > 0) loserId: loserScore,
    };
  }

  @override
  MoveAuthority authorityOf(BattleshipState state, BattleshipMove move) =>
      switch (move) {
        PlaceShip(:final playerId) => AuthoredBy(playerId),
        Fire(:final playerId) => AuthoredBy(playerId),
      };

  // --- Serialisation for Step 8 ---

  @override
  Map<String, Object?> moveToJson(BattleshipMove move) => switch (move) {
    PlaceShip(
      :final playerId,
      :final shipIndex,
      :final start,
      :final orientation,
    ) =>
      {
        'type': 'placeShip',
        'playerId': playerId,
        'shipIndex': shipIndex,
        'start': start.toJson(),
        'orientation': orientation.name,
      },
    Fire(:final playerId, :final cell) => {
      'type': 'fire',
      'playerId': playerId,
      'cell': cell.toJson(),
    },
  };

  @override
  BattleshipMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'placeShip' => PlaceShip(
          playerId: json['playerId']! as PlayerId,
          shipIndex: json['shipIndex']! as int,
          start: Cell.fromJson(json['start']! as Map<String, Object?>),
          orientation: ShipOrientation.values.byName(
            json['orientation']! as String,
          ),
        ),
        'fire' => Fire(
          playerId: json['playerId']! as PlayerId,
          cell: Cell.fromJson(json['cell']! as Map<String, Object?>),
        ),
        final unknown => throw ArgumentError(
          'Unknown Battleship move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(BattleshipView view) => {
    'phase': view.phase.name,
    'currentTurn': view.currentTurn,
    'isYourTurn': view.isYourTurn,
    'youHavePlaced': view.youHavePlaced,
    'opponentHasPlaced': view.opponentHasPlaced,
    'yourShips': view.yourShips.map((s) => s.toJson()).toList(),
    'shotsAgainstYou': view.shotsAgainstYou.map((c) => c.toJson()).toList(),
    'shotsYouMade': [
      for (final entry in view.shotsYouMade.entries)
        {'cell': entry.key.toJson(), 'result': entry.value.name},
    ],
    'lastShot': view.lastShot?.toJson(),
    'lastShotBy': view.lastShotBy,
    'lastShotHit': view.lastShotHit,
    'lastShotSunkShipName': view.lastShotSunkShipName,
    'winner': view.winner,
    'youWon': view.youWon,
  };

  @override
  BattleshipView viewFromJson(Map<String, Object?> json) => BattleshipView(
    phase: BattleshipPhase.values.byName(json['phase']! as String),
    currentTurn: json['currentTurn']! as PlayerId,
    isYourTurn: json['isYourTurn']! as bool,
    youHavePlaced: json['youHavePlaced']! as bool,
    opponentHasPlaced: json['opponentHasPlaced']! as bool,
    yourShips: (json['yourShips']! as List)
        .map((e) => PlacedShip.fromJson(e as Map<String, Object?>))
        .toList(),
    shotsAgainstYou: (json['shotsAgainstYou']! as List)
        .map((e) => Cell.fromJson(e as Map<String, Object?>))
        .toSet(),
    shotsYouMade: {
      for (final e in (json['shotsYouMade']! as List))
        Cell.fromJson((e as Map<String, Object?>)['cell']! as Map<String, Object?>):
            ShotResult.values.byName(e['result']! as String),
    },
    lastShot: json['lastShot'] == null
        ? null
        : Cell.fromJson(json['lastShot']! as Map<String, Object?>),
    lastShotBy: json['lastShotBy'] as PlayerId?,
    lastShotHit: json['lastShotHit'] as bool?,
    lastShotSunkShipName: json['lastShotSunkShipName'] as String?,
    winner: json['winner'] as PlayerId?,
    youWon: json['youWon'] as bool?,
  );
}
