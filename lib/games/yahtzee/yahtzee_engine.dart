// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'yahtzee_state.dart';

/// The rules of Yahtzee.
///
///  * **Five dice, up to three rolls a turn.** After each of the first two
///    rolls you choose which dice to keep; the rest get re-rolled. There is
///    no requirement to use all three — you may stop after the first or
///    second and score whatever you're holding.
///  * **One category per turn, never repeated.** After rolling at least
///    once, you must fill exactly one of the thirteen boxes on your own
///    scorecard with whatever your current five dice score there — including
///    a deliberate zero, if nothing fits.
///  * **Upper-section bonus.** Ones through Sixes total 63 or more (an
///    average of three-of-each) and you get 35 points on top.
///  * **Game ends when every player has filled all thirteen boxes.** Highest
///    total, bonus included, wins.
///
/// ## The dice
///
/// Same technique as [package:no_signal/games/ludo/ludo_engine.dart]'s
/// `LudoEngine.diceFor`, extended for five independent dice instead of one:
/// [RollDice] carries no numbers, only which dice are *held* — the engine
/// derives every face from [YahtzeeState.seed], the monotonic
/// [YahtzeeState.rollCount], and which of the five dice positions is being
/// asked about. A client cannot announce its own roll; the only thing it
/// controls is which dice it chooses to keep between rolls.
class YahtzeeEngine
    implements GameEngine<YahtzeeState, YahtzeeMove, YahtzeeView> {
  const YahtzeeEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 6;

  /// A large odd multiplier so consecutive rolls do not correlate, and a
  /// second, different one so the five dice in one roll don't either.
  static const _rollSalt = 104729;
  static const _dieSalt = 7919;

  @override
  YahtzeeState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Yahtzee needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Yahtzee takes at most $maxPlayers players, got ${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();

    return YahtzeeState(
      playerOrder: order,
      scorecards: {for (final id in order) id: YahtzeeScorecard.empty()},
      turnIndex: 0,
      dice: List.filled(kDiceCount, 1),
      held: List.filled(kDiceCount, false),
      rollsUsed: 0,
      rollCount: 0,
      seed: setup.seed,
    );
  }

  /// What die [dieIndex] shows on roll number [rollCount] of a round seeded
  /// [seed]. Exposed so a test can predict a roll instead of hunting for a
  /// seed that happens to behave.
  static int diceFor(int seed, int rollCount, int dieIndex) =>
      Random(seed + _rollSalt * rollCount + _dieSalt * dieIndex).nextInt(6) +
      1;

  @override
  MoveOutcome<YahtzeeState> applyMove(YahtzeeState state, YahtzeeMove move) =>
      switch (move) {
        YahtzeeRollDice(:final playerId, :final heldDiceIndices) => _roll(
          state,
          playerId,
          heldDiceIndices,
        ),
        YahtzeeChooseCategory(:final playerId, :final category) =>
          _choose(state, playerId, category),
      };

  // --- Rolling -------------------------------------------------------------

  MoveOutcome<YahtzeeState> _roll(
    YahtzeeState state,
    PlayerId playerId,
    Set<int> heldDiceIndices,
  ) {
    if (state.isFinished) return const MoveRejected('The game is over');
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (!state.canRollAgain) {
      return const MoveRejected('You have already rolled three times');
    }
    for (final i in heldDiceIndices) {
      if (i < 0 || i >= kDiceCount) {
        return MoveRejected('There is no die $i');
      }
    }
    // Holding every die (once you've rolled at least once) leaves nothing to
    // do — the UI should already be disabling Roll here.
    if (state.hasRolledThisTurn && heldDiceIndices.length == kDiceCount) {
      return const MoveRejected('All dice are held — nothing to roll');
    }

    final newDice = [
      for (var i = 0; i < kDiceCount; i++)
        heldDiceIndices.contains(i)
            ? state.dice[i]
            : diceFor(state.seed, state.rollCount, i),
    ];
    final newHeld = [
      for (var i = 0; i < kDiceCount; i++) heldDiceIndices.contains(i),
    ];

    return MoveAccepted(
      state.copyWith(
        dice: newDice,
        held: newHeld,
        rollsUsed: state.rollsUsed + 1,
        rollCount: state.rollCount + 1,
      ),
    );
  }

  // --- Scoring a category ---------------------------------------------------

  MoveOutcome<YahtzeeState> _choose(
    YahtzeeState state,
    PlayerId playerId,
    YahtzeeCategory category,
  ) {
    if (state.isFinished) return const MoveRejected('The game is over');
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (!state.hasRolledThisTurn) {
      return const MoveRejected('Roll the dice first');
    }
    final card = state.scorecardOf(playerId);
    if (card.isFilled(category)) {
      return MoveRejected('${category.label} is already filled in');
    }

    final score = YahtzeeState.scoreFor(category, state.dice);
    final scored = card.withScore(category, score);
    final scorecards = {...state.scorecards, playerId: scored};

    final nextIndex = (state.turnIndex + 1) % state.playerOrder.length;

    return MoveAccepted(
      state.copyWith(
        scorecards: scorecards,
        turnIndex: nextIndex,
        dice: List.filled(kDiceCount, 1),
        held: List.filled(kDiceCount, false),
        rollsUsed: 0,
      ),
    );
  }

  // --- Rule #3 ---------------------------------------------------------------

  @override
  YahtzeeView viewFor(YahtzeeState state, PlayerId viewer) => YahtzeeView(
    playerOrder: List.unmodifiable(state.playerOrder),
    scorecards: Map.unmodifiable(state.scorecards),
    currentPlayer: state.currentPlayer,
    yourTurn: viewer == state.currentPlayer,
    dice: List.unmodifiable(state.dice),
    held: List.unmodifiable(state.held),
    rollsUsed: state.rollsUsed,
    isFinished: state.isFinished,
  );

  @override
  bool isComplete(YahtzeeState state) => state.isFinished;

  /// Each player's own final Yahtzee total doubles as their round score —
  /// there is no separate winner-take-all step, unlike Ludo or UNO. Whoever
  /// has the highest total simply has the highest score.
  @override
  Map<PlayerId, int> roundScores(YahtzeeState state) => {
    for (final id in state.playerOrder) id: state.scorecardOf(id).total,
  };

  /// Both moves belong to whoever is named in them.
  @override
  MoveAuthority authorityOf(YahtzeeState state, YahtzeeMove move) =>
      switch (move) {
        YahtzeeRollDice(:final playerId) => AuthoredBy(playerId),
        YahtzeeChooseCategory(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format -----------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(YahtzeeMove move) => switch (move) {
    YahtzeeRollDice(:final playerId, :final heldDiceIndices) => {
      'type': 'roll',
      'playerId': playerId,
      'held': heldDiceIndices.toList()..sort(),
    },
    YahtzeeChooseCategory(:final playerId, :final category) => {
      'type': 'choose',
      'playerId': playerId,
      'category': category.name,
    },
  };

  @override
  YahtzeeMove moveFromJson(Map<String, Object?> json) => switch (json['type']
      as String?) {
    'roll' => YahtzeeRollDice(
      json['playerId']! as PlayerId,
      (json['held']! as List).cast<int>().toSet(),
    ),
    'choose' => YahtzeeChooseCategory(
      json['playerId']! as PlayerId,
      YahtzeeCategory.values.byName(json['category']! as String),
    ),
    final unknown => throw ArgumentError('Unknown Yahtzee move type: $unknown'),
  };

  @override
  Map<String, Object?> viewToJson(YahtzeeView view) => {
    'playerOrder': view.playerOrder,
    'scorecards': {
      for (final e in view.scorecards.entries)
        e.key: {
          for (final entry in e.value.entries.entries)
            entry.key.name: entry.value,
        },
    },
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'dice': view.dice,
    'held': view.held,
    'rollsUsed': view.rollsUsed,
    'isFinished': view.isFinished,
  };

  @override
  YahtzeeView viewFromJson(Map<String, Object?> json) => YahtzeeView(
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    scorecards: {
      for (final e in (json['scorecards']! as Map).entries)
        e.key as PlayerId: YahtzeeScorecard({
          for (final entry in (e.value as Map).entries)
            YahtzeeCategory.values.byName(entry.key as String):
                entry.value as int?,
        }),
    },
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    dice: (json['dice']! as List).cast<int>(),
    held: (json['held']! as List).cast<bool>(),
    rollsUsed: json['rollsUsed']! as int,
    isFinished: json['isFinished']! as bool,
  );
}
