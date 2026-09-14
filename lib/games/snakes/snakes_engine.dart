// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'snakes_state.dart';

/// The rules of Snakes and Ladders.
///
/// House rules:
///
///  * **No six needed to start.** Everybody is off on their first throw. The
///    wait-for-a-six rule belongs to Ludo and only makes this game longer.
///  * **A six throws again**, three sixes forfeits the turn.
///  * **Land on a hundred exactly.** Overshoot and you stay put, which is the
///    version that produces the long agonising finish everybody remembers.
///  * **Squares are not exclusive.** Two tokens may share one. There is no
///    capturing here; it is a race, not a fight.
///
/// The dice comes from the seed and a counter, exactly as in Ludo. See
/// [LudoEngine] for why — the argument is identical and this engine is the
/// second customer for it.
class SnakesEngine implements GameEngine<SnakesState, SnakesMove, SnakesView> {
  const SnakesEngine();

  @override
  int get minPlayers => 2;

  /// No real limit — everybody just needs a token on the board. Six keeps the
  /// wait between your throws bearable.
  @override
  int? get maxPlayers => 6;

  static const _rollSalt = 104729;

  @override
  SnakesState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Snakes and Ladders needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Snakes and Ladders takes at most $maxPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();

    return SnakesState(
      playerOrder: order,
      positions: {for (final id in order) id: kOffBoard},
      turnIndex: 0,
      consecutiveSixes: 0,
      rollCount: 0,
      seed: setup.seed,
      lastFrom: kOffBoard,
      lastTo: kOffBoard,
      lastSlide: SlideKind.none,
    );
  }

  /// The face on throw number [rollCount] of a round seeded [seed].
  static int diceFor(int seed, int rollCount) =>
      Random(seed + _rollSalt * rollCount).nextInt(6) + 1;

  @override
  MoveOutcome<SnakesState> applyMove(SnakesState state, SnakesMove move) =>
      switch (move) {
        Throw(:final playerId) => _throw(state, playerId),
      };

  MoveOutcome<SnakesState> _throw(SnakesState state, PlayerId playerId) {
    if (state.isFinished) return const MoveRejected('The round is over');
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }

    final dice = diceFor(state.seed, state.rollCount);
    final sixes = dice == 6 ? state.consecutiveSixes + 1 : 0;

    var next = state.copyWith(
      rollCount: state.rollCount + 1,
      consecutiveSixes: sixes,
      lastRoll: dice,
      lastMover: playerId,
    );

    // Three sixes and you throw away the lot, wherever you were heading.
    if (sixes >= kMaxSixes) {
      return MoveAccepted(
        _endTurn(
          next.copyWith(
            lastFrom: state.positionOf(playerId),
            lastTo: state.positionOf(playerId),
            lastSlide: SlideKind.blocked,
          ),
        ),
      );
    }

    final from = state.positionOf(playerId);
    final stepped = from + dice;

    // Overshooting the hundred leaves you where you are.
    if (stepped > kLastSquare) {
      return MoveAccepted(
        _endTurn(
          next.copyWith(
            lastFrom: from,
            lastTo: from,
            lastSlide: SlideKind.blocked,
          ),
        ),
      );
    }

    final landed = slideFrom(stepped);
    final slide = landed == stepped
        ? SlideKind.none
        : (landed > stepped ? SlideKind.ladder : SlideKind.snake);

    next = next.copyWith(
      positions: {...state.positions, playerId: landed},
      lastFrom: from,
      lastTo: landed,
      lastSlide: slide,
    );

    if (landed == kLastSquare) {
      return MoveAccepted(next.copyWith(winnerId: playerId));
    }

    // A six throws again. A ladder does not — climbing one is reward enough,
    // and 80 to 100 would otherwise be a free win plus a free throw.
    return MoveAccepted(dice == 6 ? next : _endTurn(next));
  }

  SnakesState _endTurn(SnakesState state) => state.copyWith(
    turnIndex: (state.turnIndex + 1) % state.playerOrder.length,
    consecutiveSixes: 0,
  );

  @override
  SnakesView viewFor(SnakesState state, PlayerId viewer) => SnakesView(
    playerOrder: List.unmodifiable(state.playerOrder),
    positions: Map.unmodifiable(state.positions),
    currentPlayer: state.currentPlayer,
    yourTurn: viewer == state.currentPlayer,
    lastRoll: state.lastRoll,
    lastMover: state.lastMover,
    lastFrom: state.lastFrom,
    lastTo: state.lastTo,
    lastSlide: state.lastSlide,
    consecutiveSixes: state.consecutiveSixes,
    winnerId: state.winnerId,
  );

  @override
  bool isComplete(SnakesState state) => state.isFinished;

  /// The winner collects a point for every ten squares each opponent still
  /// had to go.
  ///
  /// Same shape as every other game here: winning against three people still
  /// on square four is worth far more than beating somebody who was on
  /// ninety-eight.
  @override
  Map<PlayerId, int> roundScores(SnakesState state) {
    final winner = state.winnerId;
    if (winner == null) {
      return {for (final id in state.playerOrder) id: 0};
    }

    var owed = 0;
    for (final id in state.playerOrder) {
      if (id == winner) continue;
      owed += (kLastSquare - state.positionOf(id)) ~/ 10;
    }

    return {for (final id in state.playerOrder) id: id == winner ? owed : 0};
  }

  /// The one move belongs to whoever is named in it.
  @override
  MoveAuthority authorityOf(SnakesState state, SnakesMove move) =>
      switch (move) {
        Throw(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format --------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(SnakesMove move) => switch (move) {
    Throw(:final playerId) => {'type': 'throw', 'playerId': playerId},
  };

  @override
  SnakesMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'throw' => Throw(json['playerId']! as PlayerId),
        final unknown => throw ArgumentError(
          'Unknown Snakes and Ladders move type: $unknown',
        ),
      };

  @override
  Map<String, Object?> viewToJson(SnakesView view) => {
    'playerOrder': view.playerOrder,
    'positions': view.positions,
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'lastRoll': view.lastRoll,
    'lastMover': view.lastMover,
    'lastFrom': view.lastFrom,
    'lastTo': view.lastTo,
    'lastSlide': view.lastSlide.name,
    'consecutiveSixes': view.consecutiveSixes,
    'winnerId': view.winnerId,
  };

  @override
  SnakesView viewFromJson(Map<String, Object?> json) => SnakesView(
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    positions: (json['positions']! as Map).cast<PlayerId, int>(),
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    lastRoll: json['lastRoll'] as int?,
    lastMover: json['lastMover'] as PlayerId?,
    lastFrom: json['lastFrom']! as int,
    lastTo: json['lastTo']! as int,
    lastSlide: SlideKind.values.byName(json['lastSlide']! as String),
    consecutiveSixes: json['consecutiveSixes']! as int,
    winnerId: json['winnerId'] as PlayerId?,
  );
}
