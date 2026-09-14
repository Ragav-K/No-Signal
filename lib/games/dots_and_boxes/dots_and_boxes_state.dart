// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// Dots per side. Five dots each way makes a 4x4 grid of boxes — big enough
/// to be a real contest, small enough to finish in a sitting.
const kDots = 5;

/// Boxes per side. One fewer than the dots, in both directions.
const kBoxesPerSide = kDots - 1;

/// One horizontal edge, identified by the dot it starts at (its left end).
///
/// `row` runs 0..kDots-1 (which row of dots), `col` runs 0..kBoxesPerSide-1
/// (which gap it fills, left to right). There are `kDots * kBoxesPerSide` of
/// these — one row of horizontal edges per row of dots.
class HEdge {
  final int row;
  final int col;
  const HEdge(this.row, this.col);

  @override
  bool operator ==(Object other) =>
      other is HEdge && other.row == row && other.col == col;
  @override
  int get hashCode => Object.hash(row, col);
  @override
  String toString() => 'H($row,$col)';

  String get key => 'h_${row}_$col';
  static HEdge fromKey(String key) {
    final parts = key.split('_');
    return HEdge(int.parse(parts[1]), int.parse(parts[2]));
  }
}

/// One vertical edge, identified by the dot it starts at (its top end).
///
/// `row` runs 0..kBoxesPerSide-1 (which gap it fills, top to bottom), `col`
/// runs 0..kDots-1 (which column of dots).
class VEdge {
  final int row;
  final int col;
  const VEdge(this.row, this.col);

  @override
  bool operator ==(Object other) =>
      other is VEdge && other.row == row && other.col == col;
  @override
  int get hashCode => Object.hash(row, col);
  @override
  String toString() => 'V($row,$col)';

  String get key => 'v_${row}_$col';
  static VEdge fromKey(String key) {
    final parts = key.split('_');
    return VEdge(int.parse(parts[1]), int.parse(parts[2]));
  }
}

/// One box, identified by its top-left dot.
class BoxPos {
  final int row;
  final int col;
  const BoxPos(this.row, this.col);

  @override
  bool operator ==(Object other) =>
      other is BoxPos && other.row == row && other.col == col;
  @override
  int get hashCode => Object.hash(row, col);
  @override
  String toString() => 'Box($row,$col)';

  /// The four edges that close this box.
  HEdge get top => HEdge(row, col);
  HEdge get bottom => HEdge(row + 1, col);
  VEdge get left => VEdge(row, col);
  VEdge get right => VEdge(row, col + 1);
}

/// All boxes on the board, row-major.
List<BoxPos> get allBoxes => [
  for (var r = 0; r < kBoxesPerSide; r++)
    for (var c = 0; c < kBoxesPerSide; c++) BoxPos(r, c),
];

/// Dots and Boxes on a 4x4 grid of boxes (5x5 dots).
///
/// The two edge grids are the entire game: every horizontal and vertical
/// segment between adjacent dots, undrawn or owned by whoever drew it.
/// [boxOwners] is derived bookkeeping — a box gets an owner the instant its
/// fourth edge goes down, and never changes after.
///
/// Storing edges as maps keyed by position (rather than, say, a matrix of
/// booleans) keeps `HEdge`/`VEdge` identifiers meaningful on the wire and in
/// tests: "the edge above box (2,1)" reads the same as "row 2, col 1".
class DotsAndBoxesState {
  final List<PlayerId> playerOrder;

  /// Undrawn edges are absent from these maps; present means owned by whoever
  /// drew them.
  final Map<String, PlayerId> hEdges;
  final Map<String, PlayerId> vEdges;

  /// Undrawn boxes are absent; present means claimed by whoever completed
  /// the fourth edge.
  final Map<String, PlayerId> boxOwners;

  final int turnIndex;
  final int seed;

  const DotsAndBoxesState({
    required this.playerOrder,
    required this.hEdges,
    required this.vEdges,
    required this.boxOwners,
    required this.turnIndex,
    required this.seed,
  });

  DotsAndBoxesState copyWith({
    Map<String, PlayerId>? hEdges,
    Map<String, PlayerId>? vEdges,
    Map<String, PlayerId>? boxOwners,
    int? turnIndex,
  }) => DotsAndBoxesState(
    playerOrder: playerOrder,
    hEdges: hEdges ?? this.hEdges,
    vEdges: vEdges ?? this.vEdges,
    boxOwners: boxOwners ?? this.boxOwners,
    turnIndex: turnIndex ?? this.turnIndex,
    seed: seed,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  static const int totalEdges = kDots * kBoxesPerSide * 2;

  int get edgesDrawn => hEdges.length + vEdges.length;

  /// The board is complete once every edge is drawn — equivalently, once
  /// every box has an owner.
  bool get isFinished => edgesDrawn >= totalEdges;

  bool hEdgeDrawn(HEdge e) => hEdges.containsKey(e.key);
  bool vEdgeDrawn(VEdge e) => vEdges.containsKey(e.key);

  /// Whether [box] has all four of its edges down.
  bool boxComplete(BoxPos box) =>
      hEdgeDrawn(box.top) &&
      hEdgeDrawn(box.bottom) &&
      vEdgeDrawn(box.left) &&
      vEdgeDrawn(box.right);

  int boxCountOf(PlayerId id) =>
      boxOwners.values.where((owner) => owner == id).length;

  /// The player with the most boxes, or null if it's a tie. Only meaningful
  /// once [isFinished].
  PlayerId? get winnerId {
    if (!isFinished) return null;
    final counts = {for (final id in playerOrder) id: boxCountOf(id)};
    final best = counts.values.reduce((a, b) => a > b ? a : b);
    final leaders = counts.entries.where((e) => e.value == best).toList();
    return leaders.length == 1 ? leaders.first.key : null;
  }
}
