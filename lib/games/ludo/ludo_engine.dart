// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'ludo_state.dart';

/// The rules of Ludo.
///
/// House rules, written down so nobody argues at midnight:
///
///  * **A six to come out.** Nothing else opens the yard.
///  * **A six rolls again**, and so does a capture, and so does getting a
///    token home. Three sixes in a row and you lose the turn — otherwise a
///    lucky streak never ends and everyone else watches.
///  * **Exact count to finish.** A token one square out waits for a one.
///  * **Eight safe squares** — the four entry cells and the four stars. Land
///    anywhere else and you can be sent back to the yard.
///  * **No blocking.** Two tokens on one square do not form a wall; the second
///    one simply stands there. Blocking turns a short game into a siege.
///  * **First player home wins** and the round ends. No playing on for second.
///
/// ## The dice
///
/// The interesting part. An engine has to be pure — same state, same move,
/// same result — and a dice roll is the exact opposite of that. Two wrong
/// answers and one right one:
///
///  * *Put the number in the move.* Then a client announces its own rolls, and
///    over the radio the first thing anybody does is send `{"dice": 6}`
///    forever.
///  * *Roll inside `applyMove` with a fresh `Random()`.* Now the engine is not
///    a function, the round cannot be replayed, and the host and a client
///    reconstructing state would disagree.
///  * **Derive it from the seed and a counter kept in state.** [RollDice]
///    carries no number; it advances [LudoState.rollCount], and the value
///    falls out of `seed` and that counter. Pure, replayable, and there is
///    nothing for a client to lie about.
class LudoEngine implements GameEngine<LudoState, LudoMove, LudoView> {
  const LudoEngine();

  @override
  int get minPlayers => 2;

  /// Four sides to the board and no way round it.
  @override
  int? get maxPlayers => 4;

  static const kTokensEach = 4;

  /// A large odd multiplier so consecutive rolls do not correlate.
  static const _rollSalt = 104729;

  @override
  LudoState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Ludo needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Ludo takes at most $maxPlayers players, got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();

    // Seats are dealt the colours in board order, so two players sit opposite
    // each other rather than side by side.
    final colours = <PlayerId, LudoColour>{
      for (var i = 0; i < order.length; i++) order[i]: LudoColour.values[i],
    };

    return LudoState(
      playerOrder: order,
      colours: colours,
      tokens: {for (final id in order) id: List.filled(kTokensEach, kInYard)},
      turnIndex: 0,
      consecutiveSixes: 0,
      rollCount: 0,
      seed: setup.seed,
    );
  }

  /// What the dice shows on roll number [rollCount] of a round seeded [seed].
  ///
  /// Exposed so a test can say what a given roll will be rather than searching
  /// for a seed that happens to behave.
  static int diceFor(int seed, int rollCount) =>
      Random(seed + _rollSalt * rollCount).nextInt(6) + 1;

  @override
  MoveOutcome<LudoState> applyMove(LudoState state, LudoMove move) =>
      switch (move) {
        RollDice(:final playerId) => _roll(state, playerId),
        MoveToken() => _move(state, move),
      };

  // --- Rolling -----------------------------------------------------------

  MoveOutcome<LudoState> _roll(LudoState state, PlayerId playerId) {
    if (state.isFinished) return const MoveRejected('The round is over');
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (state.pendingRoll != null) {
      return const MoveRejected('You have already rolled — move a token');
    }

    final dice = diceFor(state.seed, state.rollCount);
    final sixes = dice == 6 ? state.consecutiveSixes + 1 : 0;
    final rolled = state.copyWith(
      rollCount: state.rollCount + 1,
      consecutiveSixes: sixes,
    );

    // Three sixes and the turn is forfeit, however good the position.
    if (sixes >= kMaxSixes) {
      return MoveAccepted(_endTurn(rolled));
    }

    // Nothing this roll can do. Very common early on, when everybody is
    // sitting in their yard waiting for a six.
    if (state.legalMoves(playerId, dice).isEmpty) {
      // A six still buys another throw even with nowhere to put it — a token
      // may be one square from home and blocked by the exact-count rule.
      if (dice == 6) {
        return MoveAccepted(rolled.copyWith(clearRoll: true));
      }
      return MoveAccepted(_endTurn(rolled));
    }

    return MoveAccepted(rolled.copyWith(pendingRoll: dice));
  }

  // --- Moving ------------------------------------------------------------

  MoveOutcome<LudoState> _move(LudoState state, MoveToken move) {
    if (state.isFinished) return const MoveRejected('The round is over');
    if (move.playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }

    final dice = state.pendingRoll;
    if (dice == null) return const MoveRejected('Roll the dice first');

    if (move.tokenIndex < 0 || move.tokenIndex >= kTokensEach) {
      return MoveRejected('There is no token ${move.tokenIndex}');
    }
    if (!state.legalMoves(move.playerId, dice).contains(move.tokenIndex)) {
      final at = state.tokensOf(move.playerId)[move.tokenIndex];
      return MoveRejected(
        at == kInYard
            ? 'That token needs a six to come out'
            : 'That token cannot move $dice',
      );
    }

    final mine = [...state.tokensOf(move.playerId)];
    final from = mine[move.tokenIndex];
    final to = from == kInYard ? 0 : from + dice;
    mine[move.tokenIndex] = to;

    final tokens = {...state.tokens, move.playerId: mine};

    // Did that land on somebody?
    var captured = false;
    final landedOn = state.ringCellFor(move.playerId, to);

    if (landedOn != null && !kSafeCells.contains(landedOn)) {
      for (final other in state.playerOrder) {
        if (other == move.playerId) continue;

        final theirs = [...tokens[other]!];
        var hit = false;
        for (var i = 0; i < theirs.length; i++) {
          if (state.ringCellFor(other, theirs[i]) == landedOn) {
            theirs[i] = kInYard;
            hit = true;
          }
        }
        if (hit) {
          tokens[other] = theirs;
          captured = true;
        }
      }
    }

    final wonIt = mine.every((t) => t == kFinish);

    if (wonIt) {
      return MoveAccepted(
        state.copyWith(
          tokens: tokens,
          clearRoll: true,
          winnerId: move.playerId,
        ),
      );
    }

    // Three things buy another throw: a six, a capture, and getting a token
    // home. All three are moments the table should feel, and all three are
    // the rule everybody already plays by.
    final again = dice == 6 || captured || to == kFinish;
    final moved = state.copyWith(tokens: tokens, clearRoll: true);

    return MoveAccepted(
      again
          // A capture or a homecoming resets the six-streak; only actual sixes
          // count towards losing the turn.
          ? moved.copyWith(consecutiveSixes: dice == 6 ? null : 0)
          : _endTurn(moved),
    );
  }

  /// Hand over to the next player and clear the turn's bookkeeping.
  LudoState _endTurn(LudoState state) => state.copyWith(
    turnIndex: (state.turnIndex + 1) % state.playerOrder.length,
    consecutiveSixes: 0,
    clearRoll: true,
  );

  // --- Rule #3 -----------------------------------------------------------

  @override
  LudoView viewFor(LudoState state, PlayerId viewer) => LudoView(
    playerOrder: List.unmodifiable(state.playerOrder),
    colours: Map.unmodifiable(state.colours),
    tokens: {
      for (final id in state.playerOrder)
        id: List.unmodifiable(state.tokensOf(id)),
    },
    currentPlayer: state.currentPlayer,
    yourTurn: viewer == state.currentPlayer,
    yourColour: state.colourOf(viewer),
    yourLegalMoves: viewer == state.currentPlayer && state.pendingRoll != null
        ? state.legalMoves(viewer, state.pendingRoll!)
        : const [],
    pendingRoll: viewer == state.currentPlayer ? state.pendingRoll : null,
    consecutiveSixes: state.consecutiveSixes,
    homeCounts: {for (final id in state.playerOrder) id: state.homeCount(id)},
    winnerId: state.winnerId,
  );

  @override
  bool isComplete(LudoState state) => state.isFinished;

  /// The winner scores a point for every enemy token still not home.
  ///
  /// So finishing while the others are still in their yards is worth a great
  /// deal, and scraping home against three nearly-finished opponents is worth
  /// very little. Same shape as UNO and Rummy: the winner collects what
  /// everybody else failed to do.
  @override
  Map<PlayerId, int> roundScores(LudoState state) {
    final winner = state.winnerId;
    if (winner == null) {
      return {for (final id in state.playerOrder) id: 0};
    }

    var owed = 0;
    for (final id in state.playerOrder) {
      if (id == winner) continue;
      owed += LudoEngine.kTokensEach - state.homeCount(id);
    }

    return {for (final id in state.playerOrder) id: id == winner ? owed : 0};
  }

  /// Both moves belong to whoever is named in them.
  ///
  /// [RollDice] matters most. It carries no number, so a forged one cannot
  /// pick a value — but it could still burn somebody else's turn, and rolling
  /// on another player's behalf is a way to waste their six.
  @override
  MoveAuthority authorityOf(LudoState state, LudoMove move) => switch (move) {
    RollDice(:final playerId) => AuthoredBy(playerId),
    MoveToken(:final playerId) => AuthoredBy(playerId),
  };

  // --- Wire format --------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(LudoMove move) => switch (move) {
    RollDice(:final playerId) => {'type': 'roll', 'playerId': playerId},
    MoveToken(:final playerId, :final tokenIndex) => {
      'type': 'move',
      'playerId': playerId,
      'tokenIndex': tokenIndex,
    },
  };

  @override
  LudoMove moveFromJson(Map<String, Object?> json) => switch (json['type']
      as String?) {
    'roll' => RollDice(json['playerId']! as PlayerId),
    'move' => MoveToken(
      playerId: json['playerId']! as PlayerId,
      tokenIndex: json['tokenIndex']! as int,
    ),
    final unknown => throw ArgumentError('Unknown Ludo move type: $unknown'),
  };

  @override
  Map<String, Object?> viewToJson(LudoView view) => {
    'playerOrder': view.playerOrder,
    'colours': {for (final e in view.colours.entries) e.key: e.value.name},
    'tokens': view.tokens,
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'yourColour': view.yourColour.name,
    'yourLegalMoves': view.yourLegalMoves,
    'pendingRoll': view.pendingRoll,
    'consecutiveSixes': view.consecutiveSixes,
    'homeCounts': view.homeCounts,
    'winnerId': view.winnerId,
  };

  @override
  LudoView viewFromJson(Map<String, Object?> json) => LudoView(
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    colours: {
      for (final e in (json['colours']! as Map).entries)
        e.key as PlayerId: LudoColour.values.byName(e.value as String),
    },
    tokens: {
      for (final e in (json['tokens']! as Map).entries)
        e.key as PlayerId: (e.value as List).cast<int>(),
    },
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    yourColour: LudoColour.values.byName(json['yourColour']! as String),
    yourLegalMoves: (json['yourLegalMoves']! as List).cast<int>(),
    pendingRoll: json['pendingRoll'] as int?,
    consecutiveSixes: json['consecutiveSixes']! as int,
    homeCounts: (json['homeCounts']! as Map).cast<PlayerId, int>(),
    winnerId: json['winnerId'] as PlayerId?,
  );
}
