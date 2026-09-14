// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// Board size. Battleship is always played on a 10x10 grid.
const int kBattleshipBoardSize = 10;

/// The classic fleet: five ships of fixed length, one of each. Index into
/// this list is a ship's stable identity for the whole round — moves refer to
/// a ship by [shipIndex], not by name, so the wire format stays small.
const List<int> kBattleshipFleetLengths = [5, 4, 3, 3, 2];

const List<String> kBattleshipFleetNames = [
  'Carrier',
  'Battleship',
  'Cruiser',
  'Submarine',
  'Destroyer',
];

enum ShipOrientation { horizontal, vertical }

/// One cell on a 10x10 grid, 0-based.
class Cell {
  final int row;
  final int col;
  const Cell(this.row, this.col);

  bool get inBounds =>
      row >= 0 &&
      row < kBattleshipBoardSize &&
      col >= 0 &&
      col < kBattleshipBoardSize;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Cell && other.row == row && other.col == col);

  @override
  int get hashCode => Object.hash(row, col);

  Map<String, Object?> toJson() => {'row': row, 'col': col};

  factory Cell.fromJson(Map<String, Object?> json) =>
      Cell(json['row']! as int, json['col']! as int);

  @override
  String toString() => 'Cell($row, $col)';
}

/// One placed ship: which fleet entry it is, where it starts, and which way
/// it points. The cells it occupies are derived, not stored — storing them
/// separately would let the two go out of sync.
class PlacedShip {
  final int shipIndex;
  final Cell start;
  final ShipOrientation orientation;

  const PlacedShip({
    required this.shipIndex,
    required this.start,
    required this.orientation,
  });

  int get length => kBattleshipFleetLengths[shipIndex];

  List<Cell> get cells => [
    for (var i = 0; i < length; i++)
      orientation == ShipOrientation.horizontal
          ? Cell(start.row, start.col + i)
          : Cell(start.row + i, start.col),
  ];

  bool get inBounds => cells.every((c) => c.inBounds);

  bool overlaps(PlacedShip other) {
    final mine = cells.toSet();
    return other.cells.any(mine.contains);
  }

  Map<String, Object?> toJson() => {
    'shipIndex': shipIndex,
    'start': start.toJson(),
    'orientation': orientation.name,
  };

  factory PlacedShip.fromJson(Map<String, Object?> json) => PlacedShip(
    shipIndex: json['shipIndex']! as int,
    start: Cell.fromJson(json['start']! as Map<String, Object?>),
    orientation: ShipOrientation.values.byName(json['orientation']! as String),
  );
}

/// One player's fleet plus every shot the *opponent* has fired at it.
class BoardState {
  final List<PlacedShip> ships;

  /// Cells the opponent has fired at on this board, whether hit or miss.
  final Set<Cell> shotsAgainst;

  const BoardState({this.ships = const [], this.shotsAgainst = const {}});

  BoardState copyWith({List<PlacedShip>? ships, Set<Cell>? shotsAgainst}) =>
      BoardState(
        ships: ships ?? this.ships,
        shotsAgainst: shotsAgainst ?? this.shotsAgainst,
      );

  bool get fleetComplete => ships.length == kBattleshipFleetLengths.length;

  Set<Cell> get occupiedCells => {for (final s in ships) ...s.cells};

  bool isHit(Cell cell) => occupiedCells.contains(cell);

  PlacedShip? shipAt(Cell cell) {
    for (final s in ships) {
      if (s.cells.contains(cell)) return s;
    }
    return null;
  }

  bool isSunk(PlacedShip ship) => ship.cells.every(shotsAgainst.contains);

  List<PlacedShip> get sunkShips => ships.where(isSunk).toList();

  bool get allSunk => ships.isNotEmpty && ships.every(isSunk);

  Map<String, Object?> toJson() => {
    'ships': ships.map((s) => s.toJson()).toList(),
    'shotsAgainst': shotsAgainst.map((c) => c.toJson()).toList(),
  };

  factory BoardState.fromJson(Map<String, Object?> json) => BoardState(
    ships: (json['ships']! as List)
        .map((e) => PlacedShip.fromJson(e as Map<String, Object?>))
        .toList(),
    shotsAgainst: (json['shotsAgainst']! as List)
        .map((e) => Cell.fromJson(e as Map<String, Object?>))
        .toSet(),
  );
}

enum BattleshipPhase {
  /// Both players are placing their five ships, each privately.
  placing,

  /// Ships are down; players take turns firing.
  firing,

  finished,
}

/// The complete truth about a round of Battleship. Both boards, full ship
/// positions included — the hiding happens in [BattleshipEngine.viewFor],
/// never here.
class BattleshipState {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, BoardState> boards;
  final BattleshipPhase phase;

  /// Whose turn it is to fire. Meaningless outside [BattleshipPhase.firing].
  final PlayerId currentTurn;

  /// The result of the most recent shot, kept so the firing player's own
  /// screen (and a rejoining client) can show "hit" / "miss" / "sunk"
  /// feedback for the shot that was *just* taken, not a future one.
  final Cell? lastShot;
  final PlayerId? lastShotBy;
  final bool? lastShotHit;
  final int? lastShotSunkShipIndex;

  final PlayerId? winner;

  const BattleshipState({
    required this.playerOrder,
    required this.boards,
    required this.phase,
    required this.currentTurn,
    this.lastShot,
    this.lastShotBy,
    this.lastShotHit,
    this.lastShotSunkShipIndex,
    this.winner,
  });

  PlayerId opponentOf(PlayerId id) =>
      playerOrder.firstWhere((p) => p != id);

  BattleshipState copyWith({
    Map<PlayerId, BoardState>? boards,
    BattleshipPhase? phase,
    PlayerId? currentTurn,
    Object? lastShot = _sentinel,
    Object? lastShotBy = _sentinel,
    Object? lastShotHit = _sentinel,
    Object? lastShotSunkShipIndex = _sentinel,
    Object? winner = _sentinel,
  }) => BattleshipState(
    playerOrder: playerOrder,
    boards: boards ?? this.boards,
    phase: phase ?? this.phase,
    currentTurn: currentTurn ?? this.currentTurn,
    lastShot: identical(lastShot, _sentinel) ? this.lastShot : lastShot as Cell?,
    lastShotBy: identical(lastShotBy, _sentinel)
        ? this.lastShotBy
        : lastShotBy as PlayerId?,
    lastShotHit: identical(lastShotHit, _sentinel)
        ? this.lastShotHit
        : lastShotHit as bool?,
    lastShotSunkShipIndex: identical(lastShotSunkShipIndex, _sentinel)
        ? this.lastShotSunkShipIndex
        : lastShotSunkShipIndex as int?,
    winner: identical(winner, _sentinel) ? this.winner : winner as PlayerId?,
  );

  bool get bothFleetsPlaced =>
      boards.values.every((b) => b.fleetComplete);
}

/// Dart note: a private sentinel object lets [BattleshipState.copyWith]
/// distinguish "caller didn't pass this" from "caller explicitly passed
/// null" for fields that are legitimately nullable (like [lastShot] before
/// the first shot). A plain `T?` default of `null` can't tell those apart.
const Object _sentinel = Object();

sealed class BattleshipMove {
  const BattleshipMove();
}

/// Place one ship of the fleet on your own board.
final class PlaceShip extends BattleshipMove {
  final PlayerId playerId;
  final int shipIndex;
  final Cell start;
  final ShipOrientation orientation;

  const PlaceShip({
    required this.playerId,
    required this.shipIndex,
    required this.start,
    required this.orientation,
  });
}

/// Fire at one cell of the opponent's board.
final class Fire extends BattleshipMove {
  final PlayerId playerId;
  final Cell cell;

  const Fire({required this.playerId, required this.cell});
}

/// One cell of the tracking grid a player keeps against their opponent:
/// nothing fired yet, a miss, or a hit (and if a hit, whether it finished a
/// ship).
enum ShotResult { unknown, miss, hit, sunk }

/// What one player is allowed to see: their own fleet in full (with any
/// enemy shots against it marked), and only a tracking grid of hit/miss for
/// the shots *they've* fired at the enemy — never the enemy's unhit ship
/// cells. That omission is the whole game.
class BattleshipView {
  final BattleshipPhase phase;
  final PlayerId currentTurn;
  final bool isYourTurn;

  /// True once you've placed all five ships. The placement UI uses this to
  /// know when to hand the phone onward.
  final bool youHavePlaced;
  final bool opponentHasPlaced;

  /// Your own ships, in full — including cells not yet fired at.
  final List<PlacedShip> yourShips;

  /// Cells the opponent has fired at on your board.
  final Set<Cell> shotsAgainstYou;

  /// Your tracking grid against the opponent: one entry per cell you've
  /// fired at (or [ShotResult.unknown] is simply absent — check with
  /// `shotsYouMade[cell]`, treating a missing key as unknown).
  final Map<Cell, ShotResult> shotsYouMade;

  final Cell? lastShot;
  final PlayerId? lastShotBy;
  final bool? lastShotHit;
  final String? lastShotSunkShipName;

  final PlayerId? winner;
  final bool? youWon;

  const BattleshipView({
    required this.phase,
    required this.currentTurn,
    required this.isYourTurn,
    required this.youHavePlaced,
    required this.opponentHasPlaced,
    required this.yourShips,
    required this.shotsAgainstYou,
    required this.shotsYouMade,
    this.lastShot,
    this.lastShotBy,
    this.lastShotHit,
    this.lastShotSunkShipName,
    this.winner,
    this.youWon,
  });
}
