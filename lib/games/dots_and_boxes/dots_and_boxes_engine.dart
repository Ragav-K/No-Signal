// PURE DART. No Flutter imports.
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'dots_and_boxes_state.dart';

/// One move: draw an edge, horizontal or vertical.
sealed class DotsAndBoxesMove {
  const DotsAndBoxesMove();
}

final class DrawHEdge extends DotsAndBoxesMove {
  final PlayerId playerId;
  final HEdge edge;
  const DrawHEdge({required this.playerId, required this.edge});
}

final class DrawVEdge extends DotsAndBoxesMove {
  final PlayerId playerId;
  final VEdge edge;
  const DrawVEdge({required this.playerId, required this.edge});
}

/// What one player is allowed to know.
///
/// Like Ludo, the board is face up — every line drawn is visible to everyone
/// at the table, so the view carries the whole state. The only thing that
/// differs between two players' views is whose turn it says it is.
class DotsAndBoxesView {
  final List<PlayerId> playerOrder;
  final Map<String, PlayerId> hEdges;
  final Map<String, PlayerId> vEdges;
  final Map<String, PlayerId> boxOwners;
  final PlayerId currentPlayer;
  final bool yourTurn;
  final Map<PlayerId, int> boxCounts;
  final PlayerId? winnerId;
  final bool isFinished;

  const DotsAndBoxesView({
    required this.playerOrder,
    required this.hEdges,
    required this.vEdges,
    required this.boxOwners,
    required this.currentPlayer,
    required this.yourTurn,
    required this.boxCounts,
    required this.isFinished,
    this.winnerId,
  });
}

/// The rules of Dots and Boxes.
///
///  * **Draw one edge per move.** Horizontal or vertical, anywhere it hasn't
///    been drawn yet.
///  * **Complete a box, go again.** Just like a capture in Ludo — see
///    `ludo_engine.dart` for the same shape of rule. An edge can complete two
///    boxes at once (the shared edge between two nearly-finished boxes), and
///    either one is enough to earn the extra turn.
///  * **The turn only passes when a move completes nothing.** A chain of
///    completions can keep one player going for many moves in a row, which is
///    the heart of the game's endgame strategy.
///  * **Most boxes wins** once every edge is drawn; equal counts draw.
///
/// No randomness at all — unlike Ludo there's no dice, so [seed] is carried
/// only for symmetry with [GameSetup] and isn't consulted by anything here.
class DotsAndBoxesEngine
    implements GameEngine<DotsAndBoxesState, DotsAndBoxesMove, DotsAndBoxesView> {
  const DotsAndBoxesEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 4;

  @override
  DotsAndBoxesState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Dots and Boxes needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Dots and Boxes takes at most $maxPlayers players, got ${setup.playerCount}',
      );
    }

    return DotsAndBoxesState(
      playerOrder: setup.players.map((p) => p.id).toList(),
      hEdges: const {},
      vEdges: const {},
      boxOwners: const {},
      turnIndex: 0,
      seed: setup.seed,
    );
  }

  @override
  MoveOutcome<DotsAndBoxesState> applyMove(
    DotsAndBoxesState state,
    DotsAndBoxesMove move,
  ) => switch (move) {
    DrawHEdge(:final playerId, :final edge) => _draw(
      state,
      playerId,
      hEdge: edge,
    ),
    DrawVEdge(:final playerId, :final edge) => _draw(
      state,
      playerId,
      vEdge: edge,
    ),
  };

  MoveOutcome<DotsAndBoxesState> _draw(
    DotsAndBoxesState state,
    PlayerId playerId, {
    HEdge? hEdge,
    VEdge? vEdge,
  }) {
    if (state.isFinished) return const MoveRejected('The round is over');
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }

    final Map<String, PlayerId> hEdges;
    final Map<String, PlayerId> vEdges;

    if (hEdge != null) {
      if (state.hEdgeDrawn(hEdge)) {
        return const MoveRejected('That line is already drawn');
      }
      hEdges = {...state.hEdges, hEdge.key: playerId};
      vEdges = state.vEdges;
    } else {
      if (state.vEdgeDrawn(vEdge!)) {
        return const MoveRejected('That line is already drawn');
      }
      hEdges = state.hEdges;
      vEdges = {...state.vEdges, vEdge.key: playerId};
    }

    // A newly drawn edge can complete at most the two boxes it borders.
    // Check every box on the board — cheap on a 4x4 grid, and it never has
    // to guess which boxes touch this edge.
    final boxOwners = {...state.boxOwners};
    var completedAny = false;
    for (final box in allBoxes) {
      final key = '${box.row}_${box.col}';
      if (boxOwners.containsKey(key)) continue;
      final complete =
          hEdges.containsKey(box.top.key) &&
          hEdges.containsKey(box.bottom.key) &&
          vEdges.containsKey(box.left.key) &&
          vEdges.containsKey(box.right.key);
      if (complete) {
        boxOwners[key] = playerId;
        completedAny = true;
      }
    }

    final next = state.copyWith(
      hEdges: hEdges,
      vEdges: vEdges,
      boxOwners: boxOwners,
    );

    // Completing a box earns another turn; a move that closes nothing hands
    // play on, exactly the "go again" shape RollDice/MoveToken use in Ludo.
    return MoveAccepted(
      completedAny
          ? next
          : next.copyWith(
              turnIndex: (state.turnIndex + 1) % state.playerOrder.length,
            ),
    );
  }

  @override
  DotsAndBoxesView viewFor(DotsAndBoxesState state, PlayerId viewer) =>
      DotsAndBoxesView(
        playerOrder: List.unmodifiable(state.playerOrder),
        hEdges: Map.unmodifiable(state.hEdges),
        vEdges: Map.unmodifiable(state.vEdges),
        boxOwners: Map.unmodifiable(state.boxOwners),
        currentPlayer: state.currentPlayer,
        yourTurn: viewer == state.currentPlayer,
        boxCounts: {
          for (final id in state.playerOrder) id: state.boxCountOf(id),
        },
        isFinished: state.isFinished,
        winnerId: state.winnerId,
      );

  @override
  bool isComplete(DotsAndBoxesState state) => state.isFinished;

  /// One point per box owned. The game's own score already is the natural
  /// scoreboard — there's no reason to scale or weight it the way Ludo does
  /// with tokens left out, since a box is worth exactly one box.
  @override
  Map<PlayerId, int> roundScores(DotsAndBoxesState state) => {
    for (final id in state.playerOrder) id: state.boxCountOf(id),
  };

  /// Every move is authored by whoever is drawing the line.
  @override
  MoveAuthority authorityOf(DotsAndBoxesState state, DotsAndBoxesMove move) =>
      switch (move) {
        DrawHEdge(:final playerId) => AuthoredBy(playerId),
        DrawVEdge(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format --------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(DotsAndBoxesMove move) => switch (move) {
    DrawHEdge(:final playerId, :final edge) => {
      'type': 'h',
      'playerId': playerId,
      'row': edge.row,
      'col': edge.col,
    },
    DrawVEdge(:final playerId, :final edge) => {
      'type': 'v',
      'playerId': playerId,
      'row': edge.row,
      'col': edge.col,
    },
  };

  @override
  DotsAndBoxesMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'h' => DrawHEdge(
          playerId: json['playerId']! as PlayerId,
          edge: HEdge(json['row']! as int, json['col']! as int),
        ),
        'v' => DrawVEdge(
          playerId: json['playerId']! as PlayerId,
          edge: VEdge(json['row']! as int, json['col']! as int),
        ),
        final unknown => throw ArgumentError(
          'Unknown Dots and Boxes move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(DotsAndBoxesView view) => {
    'playerOrder': view.playerOrder,
    'hEdges': view.hEdges,
    'vEdges': view.vEdges,
    'boxOwners': view.boxOwners,
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'boxCounts': view.boxCounts,
    'isFinished': view.isFinished,
    'winnerId': view.winnerId,
  };

  @override
  DotsAndBoxesView viewFromJson(Map<String, Object?> json) =>
      DotsAndBoxesView(
        playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
        hEdges: (json['hEdges']! as Map).cast<String, PlayerId>(),
        vEdges: (json['vEdges']! as Map).cast<String, PlayerId>(),
        boxOwners: (json['boxOwners']! as Map).cast<String, PlayerId>(),
        currentPlayer: json['currentPlayer']! as PlayerId,
        yourTurn: json['yourTurn']! as bool,
        boxCounts: (json['boxCounts']! as Map).cast<PlayerId, int>(),
        isFinished: json['isFinished']! as bool,
        winnerId: json['winnerId'] as PlayerId?,
      );
}
