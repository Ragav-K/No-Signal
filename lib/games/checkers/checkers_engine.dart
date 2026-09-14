// PURE DART. No Flutter imports.
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'checkers_state.dart';

/// The rules of American checkers (English draughts).
///
///  * **Men move one diagonal step forward, onto an empty dark square.**
///    Kings move a diagonal step either way.
///  * **Captures are mandatory.** If any piece belonging to the player on
///    turn can jump, a quiet step is refused — the player must jump, and if
///    more than one piece can, they may pick which.
///  * **A jump hops one adjacent enemy piece into the empty square directly
///    beyond it**, and that piece is removed from the board.
///  * **Multi-jumps.** If, after landing, the *same* piece has another jump
///    available, the turn is not over — the engine keeps [CheckersState.chainCell]
///    pointing at it and refuses everything except a further jump from that
///    piece. See "Multi-jump chains" below.
///  * **Kinging.** A man that reaches the far row is crowned on the spot,
///    mid-turn if need be, and immediately gains a king's backward jumps —
///    including, if one is available, as the very next hop of the multi-jump
///    chain it arrived on.
///  * **Win by attrition or by silence.** A side loses the moment it has no
///    pieces left, or — the rarer case — has pieces but not one of them can
///    move.
///
/// ## Multi-jump chains
///
/// The trickiest rule here, so it gets the same treatment Ludo's dice roll
/// got: written down before the code, not inferred from it.
///
/// A single [MovePiece] only ever represents *one* hop, jump or step — never
/// a whole chain. What makes a chain work is state, not a bigger move type:
/// after a jump lands, [_afterJump] asks the landed-on piece whether it has
/// another jump. If it does, the turn does **not** pass — [CheckersState.chainCell]
/// is set to the landing cell, and the state is otherwise handed straight
/// back with the same [CheckersState.turnIndex]. The next [MovePiece] the
/// engine will accept from this player is checked against that: its
/// `fromCell` must equal [CheckersState.chainCell], and it must be a jump,
/// or the move is refused. Only when a landed piece has no further jump does
/// the turn actually change hands and [CheckersState.chainCell] clear.
///
/// This is why a client cannot "forget" to keep jumping: every move it sends
/// mid-chain that isn't the mandated next jump bounces with a reason, the
/// same as any other illegal move. There is nothing implicit about it — the
/// state says, in one field, exactly which piece owes another jump.
class CheckersEngine implements GameEngine<CheckersState, CheckersMove, CheckersView> {
  const CheckersEngine();

  @override
  int get minPlayers => 2;

  @override
  int get maxPlayers => 2;

  @override
  CheckersState createInitialState(GameSetup setup) {
    if (setup.playerCount != 2) {
      throw ArgumentError(
        'Checkers is for exactly 2 players, got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();
    final sides = <PlayerId, CheckerSide>{
      order[0]: CheckerSide.dark,
      order[1]: CheckerSide.light,
    };

    final board = List<CheckerPiece?>.filled(kSquareCount, null);
    for (var row = 0; row < kBoardSize; row++) {
      for (var col = 0; col < kBoardSize; col++) {
        if (!isDarkSquare(row, col)) continue;
        if (row <= 2) {
          board[cellOf(row, col)] = const CheckerPiece(side: CheckerSide.dark);
        } else if (row >= 5) {
          board[cellOf(row, col)] = const CheckerPiece(side: CheckerSide.light);
        }
      }
    }

    return CheckersState(
      playerOrder: order,
      sides: sides,
      board: board,
      turnIndex: 0,
    );
  }

  @override
  MoveOutcome<CheckersState> applyMove(CheckersState state, CheckersMove move) =>
      switch (move) {
        MovePiece() => _move(state, move),
      };

  MoveOutcome<CheckersState> _move(CheckersState state, MovePiece move) {
    if (state.isFinished) return const MoveRejected('The game is over');
    if (move.playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }

    final side = state.sideOf(move.playerId);
    final piece = state.pieceAt(move.fromCell);
    if (piece == null || piece.side != side) {
      return const MoveRejected('That is not your piece');
    }

    // Mid multi-jump, only the chained piece may move.
    if (state.chainCell != null && move.fromCell != state.chainCell) {
      return const MoveRejected('Finish jumping with the same piece first');
    }

    final jumps = state.jumpsFrom(move.fromCell);
    final jump = jumps.where((j) => j.to == move.toCell).firstOrNull;

    if (jump != null) {
      return MoveAccepted(_applyJump(state, jump));
    }

    // Not a jump from this square. A quiet step is only legal if nothing on
    // the board can jump — the mandatory-capture rule — and it is never
    // legal mid-chain, since a chain only ever continues by jumping.
    if (state.chainCell != null) {
      return const MoveRejected('You must keep jumping with this piece');
    }
    if (state.mustCapture(side)) {
      return const MoveRejected('A capture is available — you must take it');
    }
    if (!state.simpleMovesFrom(move.fromCell).contains(move.toCell)) {
      return const MoveRejected('That is not a legal move');
    }

    return MoveAccepted(_applyStep(state, move.fromCell, move.toCell));
  }

  CheckersState _applyStep(CheckersState state, int from, int to) {
    final board = [...state.board];
    final piece = board[from]!;
    board[from] = null;
    board[to] = rowOf(to) == piece.side.kingRow ? piece.crowned() : piece;
    return _endTurn(state.copyWith(board: board, clearChain: true));
  }

  CheckersState _applyJump(CheckersState state, CheckersJump jump) {
    final board = [...state.board];
    final piece = board[jump.from]!;
    board[jump.from] = null;
    board[jump.over] = null;
    final crowned = rowOf(jump.to) == piece.side.kingRow && !piece.isKing;
    board[jump.to] = crowned ? piece.crowned() : piece;

    final side = piece.side;
    final jumped = state.copyWith(board: board);

    // A king crowned by this very jump does not chain into a further jump
    // on the same turn in most house rules, but American checkers has no
    // such restriction — a newly-crowned king may keep jumping immediately
    // if one is on offer. Simplicity wins: just ask the landed piece.
    final more = jumped.jumpsFrom(jump.to);
    if (more.isNotEmpty) {
      return jumped.copyWith(chainCell: jump.to);
    }

    return _endTurn(jumped.copyWith(clearChain: true), justMovedSide: side);
  }

  /// Hand over to the other player, checking first whether the move that
  /// just landed ended the game.
  CheckersState _endTurn(CheckersState state, {CheckerSide? justMovedSide}) {
    final next = (state.turnIndex + 1) % state.playerOrder.length;
    final nextSide = state.sideOf(state.playerOrder[next]);

    // The side about to move loses if it has been wiped out or is unable to
    // move at all — the two ways a checkers game ends besides resignation.
    if (state.pieceCountOf(nextSide) == 0 || !state.hasAnyMove(nextSide)) {
      final winner = state.playerOrder.firstWhere(
        (id) => state.sideOf(id) != nextSide,
      );
      return state.copyWith(turnIndex: next, clearChain: true, winnerId: winner);
    }

    return state.copyWith(turnIndex: next, clearChain: true);
  }

  @override
  CheckersView viewFor(CheckersState state, PlayerId viewer) {
    final legalMoves = <int, List<int>>{};

    if (!state.isFinished && viewer == state.currentPlayer) {
      final side = state.sideOf(viewer);

      if (state.chainCell != null) {
        legalMoves[state.chainCell!] = [
          for (final j in state.jumpsFrom(state.chainCell!)) j.to,
        ];
      } else if (state.mustCapture(side)) {
        for (final cell in state.cellsOf(side)) {
          final jumps = state.jumpsFrom(cell);
          if (jumps.isNotEmpty) {
            legalMoves[cell] = [for (final j in jumps) j.to];
          }
        }
      } else {
        for (final cell in state.cellsOf(side)) {
          final steps = state.simpleMovesFrom(cell);
          if (steps.isNotEmpty) legalMoves[cell] = steps;
        }
      }
    }

    return CheckersView(
      playerOrder: List.unmodifiable(state.playerOrder),
      sides: Map.unmodifiable(state.sides),
      board: List.unmodifiable(state.board),
      currentPlayer: state.currentPlayer,
      yourTurn: viewer == state.currentPlayer,
      yourSide: state.sideOf(viewer),
      legalMoves: legalMoves,
      pieceCounts: {
        for (final id in state.playerOrder)
          id: state.pieceCountOf(state.sideOf(id)),
      },
      winnerId: state.winnerId,
    );
  }

  @override
  bool isComplete(CheckersState state) => state.isFinished;

  /// Flat win bonus, worth more than any material advantage on its own,
  /// plus one point per opposing piece that never made it off the board —
  /// so a total wipeout scores better than winning by stalemate against a
  /// still-full board. Same shape as Ludo: the winner collects a bonus for
  /// what the loser failed to hang on to.
  static const kWinBonus = 10;

  @override
  Map<PlayerId, int> roundScores(CheckersState state) {
    final winner = state.winnerId;
    if (winner == null) {
      return {for (final id in state.playerOrder) id: 0};
    }

    final loser = state.playerOrder.firstWhere((id) => id != winner);
    final captured = kMenPerSide - state.pieceCountOf(state.sideOf(loser));

    return {
      for (final id in state.playerOrder)
        id: id == winner ? kWinBonus + captured : 0,
    };
  }

  /// The only move belongs to whoever is named in it.
  @override
  MoveAuthority authorityOf(CheckersState state, CheckersMove move) =>
      switch (move) {
        MovePiece(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format --------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(CheckersMove move) => switch (move) {
    MovePiece(:final playerId, :final fromCell, :final toCell) => {
      'type': 'move',
      'playerId': playerId,
      'fromCell': fromCell,
      'toCell': toCell,
    },
  };

  @override
  CheckersMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'move' => MovePiece(
          playerId: json['playerId']! as PlayerId,
          fromCell: json['fromCell']! as int,
          toCell: json['toCell']! as int,
        ),
        final unknown => throw ArgumentError('Unknown Checkers move type: $unknown'),
      };

  @override
  Map<String, Object?> viewToJson(CheckersView view) => {
    'playerOrder': view.playerOrder,
    'sides': {for (final e in view.sides.entries) e.key: e.value.name},
    'board': [
      for (final p in view.board)
        p == null ? null : {'side': p.side.name, 'isKing': p.isKing},
    ],
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'yourSide': view.yourSide.name,
    'legalMoves': {
      for (final e in view.legalMoves.entries) '${e.key}': e.value,
    },
    'pieceCounts': view.pieceCounts,
    'winnerId': view.winnerId,
  };

  @override
  CheckersView viewFromJson(Map<String, Object?> json) => CheckersView(
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    sides: {
      for (final e in (json['sides']! as Map).entries)
        e.key as PlayerId: CheckerSide.values.byName(e.value as String),
    },
    board: [
      for (final p in json['board']! as List)
        p == null
            ? null
            : CheckerPiece(
                side: CheckerSide.values.byName(
                  (p as Map)['side'] as String,
                ),
                isKing: p['isKing'] as bool,
              ),
    ],
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    yourSide: CheckerSide.values.byName(json['yourSide']! as String),
    legalMoves: {
      for (final e in (json['legalMoves']! as Map).entries)
        int.parse(e.key as String): (e.value as List).cast<int>(),
    },
    pieceCounts: (json['pieceCounts']! as Map).cast<PlayerId, int>(),
    winnerId: json['winnerId'] as PlayerId?,
  );
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
