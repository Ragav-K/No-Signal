// PURE DART. No Flutter imports.
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'connect_four_state.dart';

/// The rules of Connect Four.
///
///  * **Two players, one grid.** Seven columns, six rows.
///  * **Discs fall.** A drop always lands on the lowest empty cell in its
///    column — there is no such thing as choosing a row.
///  * **Four in a row wins** — horizontal, vertical, or either diagonal.
///  * **A full board with no winner is a draw.**
///
/// Unlike Ludo there is nothing here that needs hiding behind a seed: no dice,
/// no shuffle, nothing a client could pre-compute by watching the numbers.
/// Every move is exactly what it says on the tin, which makes this engine the
/// simplest one in the app.
class ConnectFourEngine
    implements GameEngine<ConnectFourState, ConnectFourMove, ConnectFourView> {
  const ConnectFourEngine();

  @override
  int get minPlayers => 2;

  /// Two discs, two seats — there is no version of this game with a third
  /// colour.
  @override
  int? get maxPlayers => 2;

  @override
  ConnectFourState createInitialState(GameSetup setup) {
    if (setup.playerCount != minPlayers) {
      throw ArgumentError(
        'Connect Four needs exactly $minPlayers players, got '
        '${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();
    final colours = <PlayerId, ConnectFourDisc>{
      order[0]: ConnectFourDisc.red,
      order[1]: ConnectFourDisc.yellow,
    };

    return ConnectFourState(
      playerOrder: order,
      colours: colours,
      cells: List.filled(kColumns * kRows, null),
      turnIndex: 0,
    );
  }

  @override
  MoveOutcome<ConnectFourState> applyMove(
    ConnectFourState state,
    ConnectFourMove move,
  ) => switch (move) {
    DropDisc() => _drop(state, move),
  };

  MoveOutcome<ConnectFourState> _drop(ConnectFourState state, DropDisc move) {
    if (state.isFinished) return const MoveRejected('The round is over');
    if (move.playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (move.column < 0 || move.column >= kColumns) {
      return MoveRejected('There is no column ${move.column}');
    }

    final row = state.landingRow(move.column);
    if (row == null) return const MoveRejected('That column is full');

    final disc = state.colourOf(move.playerId);
    final cells = [...state.cells];
    cells[move.column * kRows + row] = disc;

    final dropped = state.copyWith(cells: cells);
    final line = dropped.winningLineThrough(move.column, row, disc);

    if (line != null) {
      return MoveAccepted(
        dropped.copyWith(winnerId: move.playerId, winningLine: line),
      );
    }

    if (dropped.boardFull) {
      return MoveAccepted(dropped.copyWith(isDraw: true));
    }

    return MoveAccepted(
      dropped.copyWith(turnIndex: (state.turnIndex + 1) % 2),
    );
  }

  @override
  ConnectFourView viewFor(ConnectFourState state, PlayerId viewer) =>
      ConnectFourView(
        playerOrder: List.unmodifiable(state.playerOrder),
        colours: Map.unmodifiable(state.colours),
        cells: List.unmodifiable(state.cells),
        currentPlayer: state.currentPlayer,
        yourTurn: viewer == state.currentPlayer,
        yourColour: state.colourOf(viewer),
        winnerId: state.winnerId,
        winningLine: state.winningLine,
        isDraw: state.isDraw,
      );

  @override
  bool isComplete(ConnectFourState state) => state.isFinished;

  /// The winner takes four points — one per disc in the winning line, so a
  /// win always scores the same regardless of how the board got there. A
  /// draw is worth something small to both players rather than nothing, the
  /// same reasoning Uno and Rummy use for a round that fizzles: showing up
  /// and finishing the board should count for more than zero.
  @override
  Map<PlayerId, int> roundScores(ConnectFourState state) {
    if (state.winnerId != null) {
      return {
        for (final id in state.playerOrder)
          id: id == state.winnerId ? 4 : 0,
      };
    }
    if (state.isDraw) {
      return {for (final id in state.playerOrder) id: 1};
    }
    return {for (final id in state.playerOrder) id: 0};
  }

  /// A drop belongs to whoever is named in it — the only move there is.
  @override
  MoveAuthority authorityOf(ConnectFourState state, ConnectFourMove move) =>
      switch (move) {
        DropDisc(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format --------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(ConnectFourMove move) => switch (move) {
    DropDisc(:final playerId, :final column) => {
      'type': 'drop',
      'playerId': playerId,
      'column': column,
    },
  };

  @override
  ConnectFourMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'drop' => DropDisc(
          playerId: json['playerId']! as PlayerId,
          column: json['column']! as int,
        ),
        final unknown =>
          throw ArgumentError('Unknown Connect Four move type: $unknown'),
      };

  @override
  Map<String, Object?> viewToJson(ConnectFourView view) => {
    'playerOrder': view.playerOrder,
    'colours': {for (final e in view.colours.entries) e.key: e.value.name},
    'cells': [for (final c in view.cells) c?.name],
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'yourColour': view.yourColour.name,
    'winnerId': view.winnerId,
    'winningLine': [
      for (final (col, row) in view.winningLine) [col, row],
    ],
    'isDraw': view.isDraw,
  };

  @override
  ConnectFourView viewFromJson(Map<String, Object?> json) => ConnectFourView(
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    colours: {
      for (final e in (json['colours']! as Map).entries)
        e.key as PlayerId: ConnectFourDisc.values.byName(e.value as String),
    },
    cells: [
      for (final c in json['cells']! as List)
        c == null ? null : ConnectFourDisc.values.byName(c as String),
    ],
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    yourColour: ConnectFourDisc.values.byName(json['yourColour']! as String),
    winnerId: json['winnerId'] as PlayerId?,
    winningLine: [
      for (final pair in json['winningLine']! as List)
        ((pair as List)[0] as int, pair[1] as int),
    ],
    isDraw: json['isDraw']! as bool,
  );
}
