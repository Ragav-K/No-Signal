// PURE DART. No Flutter imports.
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'tic_tac_toe_state.dart';

/// The rules of Tic-Tac-Toe.
///
/// About as simple as a [GameEngine] gets, which makes it a decent second
/// example alongside Ludo: exactly two players, one move type, no dice, no
/// hidden information. The first seated player plays X and moves first — the
/// same "seat order decides" trick Ludo uses for colours, so nobody has to
/// call it at the table.
class TicTacToeEngine
    implements GameEngine<TicTacToeState, TicTacToeMove, TicTacToeView> {
  const TicTacToeEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 2;

  @override
  TicTacToeState createInitialState(GameSetup setup) {
    if (setup.playerCount != 2) {
      throw ArgumentError(
        'Tic-Tac-Toe needs exactly 2 players, got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();
    final marks = <PlayerId, Mark>{order[0]: Mark.x, order[1]: Mark.o};

    return TicTacToeState(
      cells: List<PlayerId?>.filled(kBoardSize, null),
      playerOrder: order,
      marks: marks,
      turnIndex: 0,
    );
  }

  @override
  MoveOutcome<TicTacToeState> applyMove(
    TicTacToeState state,
    TicTacToeMove move,
  ) => switch (move) {
    PlaceMark() => _place(state, move),
  };

  MoveOutcome<TicTacToeState> _place(TicTacToeState state, PlaceMark move) {
    if (state.isFinished) return const MoveRejected('The round is over');
    if (move.playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (move.cellIndex < 0 || move.cellIndex >= kBoardSize) {
      return MoveRejected('There is no cell ${move.cellIndex}');
    }
    if (state.cells[move.cellIndex] != null) {
      return const MoveRejected('That cell is already taken');
    }

    final cells = [...state.cells];
    cells[move.cellIndex] = move.playerId;

    final found = TicTacToeState.findWinner(cells);
    if (found != null) {
      return MoveAccepted(
        state.copyWith(
          cells: cells,
          winnerId: found.winner,
          winningLine: found.line,
        ),
      );
    }

    final full = cells.every((c) => c != null);
    if (full) {
      return MoveAccepted(state.copyWith(cells: cells, isDraw: true));
    }

    return MoveAccepted(
      state.copyWith(
        cells: cells,
        turnIndex: (state.turnIndex + 1) % state.playerOrder.length,
      ),
    );
  }

  // --- Rule #3 -----------------------------------------------------------

  @override
  TicTacToeView viewFor(TicTacToeState state, PlayerId viewer) =>
      TicTacToeView(
        cells: List.unmodifiable(state.cells),
        playerOrder: List.unmodifiable(state.playerOrder),
        marks: Map.unmodifiable(state.marks),
        currentPlayer: state.currentPlayer,
        yourTurn: viewer == state.currentPlayer,
        yourMark: state.markOf(viewer),
        winnerId: state.winnerId,
        winningLine: List.unmodifiable(state.winningLine),
        isDraw: state.isDraw,
      );

  @override
  bool isComplete(TicTacToeState state) => state.isFinished;

  /// The winner scores 3, a draw scores both players 1, and a loss scores 0.
  ///
  /// Three for a win keeps a win clearly worth more than a draw, and one each
  /// for a draw means a cautious, well-played game still nets something —
  /// nobody walks away from a draw with nothing, which matters more here than
  /// in Ludo because a draw is a completely normal, skillful outcome in
  /// Tic-Tac-Toe rather than an edge case.
  @override
  Map<PlayerId, int> roundScores(TicTacToeState state) {
    if (state.winnerId != null) {
      return {
        for (final id in state.playerOrder) id: id == state.winnerId ? 3 : 0,
      };
    }
    if (state.isDraw) {
      return {for (final id in state.playerOrder) id: 1};
    }
    return {for (final id in state.playerOrder) id: 0};
  }

  /// Placing a mark belongs to whoever is named in it — nobody may claim a
  /// cell on the other player's behalf.
  @override
  MoveAuthority authorityOf(TicTacToeState state, TicTacToeMove move) =>
      switch (move) {
        PlaceMark(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format --------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(TicTacToeMove move) => switch (move) {
    PlaceMark(:final playerId, :final cellIndex) => {
      'type': 'place',
      'playerId': playerId,
      'cellIndex': cellIndex,
    },
  };

  @override
  TicTacToeMove moveFromJson(Map<String, Object?> json) => switch (json['type']
      as String?) {
    'place' => PlaceMark(
      playerId: json['playerId']! as PlayerId,
      cellIndex: json['cellIndex']! as int,
    ),
    final unknown =>
      throw ArgumentError('Unknown Tic-Tac-Toe move type: $unknown'),
  };

  @override
  Map<String, Object?> viewToJson(TicTacToeView view) => {
    'cells': view.cells,
    'playerOrder': view.playerOrder,
    'marks': {for (final e in view.marks.entries) e.key: e.value.name},
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'yourMark': view.yourMark.name,
    'winnerId': view.winnerId,
    'winningLine': view.winningLine,
    'isDraw': view.isDraw,
  };

  @override
  TicTacToeView viewFromJson(Map<String, Object?> json) => TicTacToeView(
    cells: (json['cells']! as List).cast<PlayerId?>(),
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    marks: {
      for (final e in (json['marks']! as Map).entries)
        e.key as PlayerId: Mark.values.byName(e.value as String),
    },
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    yourMark: Mark.values.byName(json['yourMark']! as String),
    winnerId: json['winnerId'] as PlayerId?,
    winningLine: (json['winningLine']! as List).cast<int>(),
    isDraw: json['isDraw']! as bool,
  );
}
