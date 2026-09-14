// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// The thirteen boxes on a Yahtzee scorecard.
///
/// Order matches a physical scorecard: the upper section (ones through
/// sixes, which feed the bonus) followed by the lower section.
enum YahtzeeCategory {
  ones,
  twos,
  threes,
  fours,
  fives,
  sixes,
  threeOfAKind,
  fourOfAKind,
  fullHouse,
  smallStraight,
  largeStraight,
  yahtzee,
  chance,
}

extension YahtzeeCategoryInfo on YahtzeeCategory {
  String get label => switch (this) {
    YahtzeeCategory.ones => 'Ones',
    YahtzeeCategory.twos => 'Twos',
    YahtzeeCategory.threes => 'Threes',
    YahtzeeCategory.fours => 'Fours',
    YahtzeeCategory.fives => 'Fives',
    YahtzeeCategory.sixes => 'Sixes',
    YahtzeeCategory.threeOfAKind => 'Three of a Kind',
    YahtzeeCategory.fourOfAKind => 'Four of a Kind',
    YahtzeeCategory.fullHouse => 'Full House',
    YahtzeeCategory.smallStraight => 'Small Straight',
    YahtzeeCategory.largeStraight => 'Large Straight',
    YahtzeeCategory.yahtzee => 'Yahtzee',
    YahtzeeCategory.chance => 'Chance',
  };

  /// The six categories that count toward the upper-section bonus.
  bool get isUpper => index <= YahtzeeCategory.sixes.index;
}

/// How many dice a turn works with, and the rolls you're allowed.
const kDiceCount = 5;
const kMaxRolls = 3;

/// Total of the upper section needed to earn the bonus.
const kUpperBonusThreshold = 63;

/// The bonus itself.
const kUpperBonusPoints = 35;

/// A player's scorecard: each of the 13 categories is either still open, or
/// holds the score it was filled in with (0 is a legitimate score — a
/// deliberately zeroed category — so this can't just be `Map<..., int>` with
/// "missing" standing in for "unfilled").
class YahtzeeScorecard {
  final Map<YahtzeeCategory, int?> entries;

  const YahtzeeScorecard(this.entries);

  factory YahtzeeScorecard.empty() =>
      YahtzeeScorecard({for (final c in YahtzeeCategory.values) c: null});

  bool isFilled(YahtzeeCategory c) => entries[c] != null;

  bool get isComplete => YahtzeeCategory.values.every(isFilled);

  int? scoreOf(YahtzeeCategory c) => entries[c];

  YahtzeeScorecard withScore(YahtzeeCategory c, int score) =>
      YahtzeeScorecard({...entries, c: score});

  /// Sum of the upper six boxes that have been filled in.
  int get upperTotal => YahtzeeCategory.values
      .where((c) => c.isUpper)
      .map((c) => entries[c] ?? 0)
      .fold(0, (a, b) => a + b);

  bool get earnsUpperBonus => upperTotal >= kUpperBonusThreshold;

  /// Sum of every filled box, upper and lower, plus the bonus if earned.
  int get total {
    final filled = entries.values.whereType<int>().fold(0, (a, b) => a + b);
    return filled + (earnsUpperBonus ? kUpperBonusPoints : 0);
  }
}

/// The state of one round of Yahtzee.
///
/// The five dice belong to whoever's turn it is; nobody else's dice are ever
/// modelled because a turn is finished (scored) before the next player's
/// dice exist. [held] marks which of the current five are kept between
/// rolls. [rollsUsed] counts up to [kMaxRolls]; a category may only be chosen
/// once at least one roll has happened this turn.
///
/// [rollCount] is the same trick as Ludo's dice: a monotonic counter, never a
/// fresh `Random()`, so [seed] plus [rollCount] plus which die is being asked
/// about is all a face ever depends on. See [YahtzeeEngine.diceFor].
class YahtzeeState {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, YahtzeeScorecard> scorecards;
  final int turnIndex;

  final List<int> dice;
  final List<bool> held;
  final int rollsUsed;

  final int rollCount;
  final int seed;

  const YahtzeeState({
    required this.playerOrder,
    required this.scorecards,
    required this.turnIndex,
    required this.dice,
    required this.held,
    required this.rollsUsed,
    required this.rollCount,
    required this.seed,
  });

  YahtzeeState copyWith({
    Map<PlayerId, YahtzeeScorecard>? scorecards,
    int? turnIndex,
    List<int>? dice,
    List<bool>? held,
    int? rollsUsed,
    int? rollCount,
  }) => YahtzeeState(
    playerOrder: playerOrder,
    scorecards: scorecards ?? this.scorecards,
    turnIndex: turnIndex ?? this.turnIndex,
    dice: dice ?? this.dice,
    held: held ?? this.held,
    rollsUsed: rollsUsed ?? this.rollsUsed,
    rollCount: rollCount ?? this.rollCount,
    seed: seed,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  YahtzeeScorecard scorecardOf(PlayerId id) => scorecards[id]!;

  bool get hasRolledThisTurn => rollsUsed > 0;

  bool get canRollAgain => rollsUsed < kMaxRolls;

  /// The round ends once every player has filled all thirteen boxes.
  bool get isFinished =>
      playerOrder.every((id) => scorecardOf(id).isComplete);

  // --- Scoring a hand of five dice ---------------------------------------
  //
  // Static so a widget can preview "what would this roll score in that
  // category" without touching engine internals, and so tests can hit each
  // rule directly.

  static int _countOf(List<int> dice, int face) =>
      dice.where((d) => d == face).length;

  static int _sumOfFace(List<int> dice, int face) => face * _countOf(dice, face);

  static int upperScore(List<int> dice, int face) => _sumOfFace(dice, face);

  static int sumAll(List<int> dice) => dice.fold(0, (a, b) => a + b);

  /// Three (or more) dice sharing a face: the total of all five dice.
  static int threeOfAKindScore(List<int> dice) {
    for (var face = 1; face <= 6; face++) {
      if (_countOf(dice, face) >= 3) return sumAll(dice);
    }
    return 0;
  }

  /// Four (or more) dice sharing a face: the total of all five dice.
  static int fourOfAKindScore(List<int> dice) {
    for (var face = 1; face <= 6; face++) {
      if (_countOf(dice, face) >= 4) return sumAll(dice);
    }
    return 0;
  }

  /// A three-of-a-kind and a pair — 25 flat, regardless of the faces.
  ///
  /// Five of a kind counts too, in the common house rule this app follows:
  /// five dice the same can be read as three-of-a-kind-plus-a-pair of the
  /// same face, so it still satisfies "a triple and a pair". Grouping by
  /// count and checking for {3, 2} (or a single group of 5) is what makes
  /// that fall out for free, rather than special-casing it.
  static int fullHouseScore(List<int> dice) {
    final counts = <int, int>{};
    for (final d in dice) {
      counts[d] = (counts[d] ?? 0) + 1;
    }
    final sizes = counts.values.toSet();
    if (sizes.containsAll({3, 2})) return 25;
    if (sizes.contains(5)) return 25;
    return 0;
  }

  /// Four in a row, e.g. 2-3-4-5. Duplicate dice are ignored — only the set
  /// of distinct faces matters.
  static int smallStraightScore(List<int> dice) {
    final faces = dice.toSet();
    const runs = [
      {1, 2, 3, 4},
      {2, 3, 4, 5},
      {3, 4, 5, 6},
    ];
    for (final run in runs) {
      if (faces.containsAll(run)) return 30;
    }
    return 0;
  }

  /// All five in a row, e.g. 1-2-3-4-5 or 2-3-4-5-6.
  static int largeStraightScore(List<int> dice) {
    final faces = dice.toSet();
    if (faces.length != 5) return 0;
    const runs = [
      {1, 2, 3, 4, 5},
      {2, 3, 4, 5, 6},
    ];
    for (final run in runs) {
      if (faces.containsAll(run)) return 40;
    }
    return 0;
  }

  /// All five dice the same: 50 points.
  static int yahtzeeScore(List<int> dice) {
    if (dice.length != kDiceCount) return 0;
    return dice.every((d) => d == dice.first) ? 50 : 0;
  }

  /// No pattern required — just the total of all five dice.
  static int chanceScore(List<int> dice) => sumAll(dice);

  /// What [dice] would score in [category]. The one function both the
  /// engine (to apply a [ChooseCategory] move) and the UI (to preview a tap)
  /// call, so the two can never disagree about a score.
  static int scoreFor(YahtzeeCategory category, List<int> dice) =>
      switch (category) {
        YahtzeeCategory.ones => upperScore(dice, 1),
        YahtzeeCategory.twos => upperScore(dice, 2),
        YahtzeeCategory.threes => upperScore(dice, 3),
        YahtzeeCategory.fours => upperScore(dice, 4),
        YahtzeeCategory.fives => upperScore(dice, 5),
        YahtzeeCategory.sixes => upperScore(dice, 6),
        YahtzeeCategory.threeOfAKind => threeOfAKindScore(dice),
        YahtzeeCategory.fourOfAKind => fourOfAKindScore(dice),
        YahtzeeCategory.fullHouse => fullHouseScore(dice),
        YahtzeeCategory.smallStraight => smallStraightScore(dice),
        YahtzeeCategory.largeStraight => largeStraightScore(dice),
        YahtzeeCategory.yahtzee => yahtzeeScore(dice),
        YahtzeeCategory.chance => chanceScore(dice),
      };
}

/// Everything a player can do.
sealed class YahtzeeMove {
  const YahtzeeMove();
}

/// Roll the dice you haven't held, consuming one of your three rolls.
final class YahtzeeRollDice extends YahtzeeMove {
  final PlayerId playerId;

  /// Indices (0–4) of the dice to keep as they are. Everything else is
  /// re-rolled.
  final Set<int> heldDiceIndices;

  const YahtzeeRollDice(this.playerId, this.heldDiceIndices);
}

/// Score the current roll into one still-open category, ending your turn.
final class YahtzeeChooseCategory extends YahtzeeMove {
  final PlayerId playerId;
  final YahtzeeCategory category;
  const YahtzeeChooseCategory(this.playerId, this.category);
}

/// What one player is allowed to know.
///
/// Same story as Ludo: the scorecard is face up, there is nothing to hide,
/// so every player's view carries every player's scorecard. The only things
/// that differ between viewers are [yourTurn] and, while it is your turn,
/// the live dice.
class YahtzeeView {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, YahtzeeScorecard> scorecards;
  final PlayerId currentPlayer;
  final bool yourTurn;

  final List<int> dice;
  final List<bool> held;
  final int rollsUsed;

  final bool isFinished;

  const YahtzeeView({
    required this.playerOrder,
    required this.scorecards,
    required this.currentPlayer,
    required this.yourTurn,
    required this.dice,
    required this.held,
    required this.rollsUsed,
    required this.isFinished,
  });
}
