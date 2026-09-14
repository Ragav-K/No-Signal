// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// The four sides of the board.
enum LudoColour { red, green, yellow, blue }

extension LudoColourInfo on LudoColour {
  String get label => switch (this) {
    LudoColour.red => 'Red',
    LudoColour.green => 'Green',
    LudoColour.yellow => 'Yellow',
    LudoColour.blue => 'Blue',
  };

  /// Where this colour joins the ring. Thirteen apart, so the four sides are
  /// evenly spaced round the board.
  int get entryCell => index * 13;
}

/// The shared ring every token walks round.
const kRingCells = 52;

/// Steps on the ring before a token turns into its own home column.
///
/// Fifty-one, not fifty-two — the number that trips everybody up. A token
/// walks the whole ring *except* the square it started on, and turns into its
/// own column from the square before it. Use 52 and every colour sails one
/// past its own turning; the board test checks all four.
const kRingSteps = 51;

/// Cells in the home column.
const kHomeSteps = 6;

/// Progress value meaning "all the way home".
///
/// A token walks 51 ring steps (progress 0–50), then six more up its own
/// column (51–56). It must land on 56 exactly — overshooting is not allowed.
const kFinish = kRingSteps + kHomeSteps - 1;

/// A token sitting in its yard, not yet on the board.
const kInYard = -1;

/// Cells nobody can be knocked off.
///
/// The four entry cells plus the four starred cells between them. Landing on
/// one is the only rest you get — everywhere else, somebody can send you back
/// to the beginning.
const kSafeCells = <int>{0, 8, 13, 21, 26, 34, 39, 47};

/// Three sixes in a row and you lose the turn.
///
/// Without this a lucky streak never ends and everybody else watches. It is
/// also the rule most people at the table already know.
const kMaxSixes = 3;

/// One player's four tokens, and where each of them is.
///
/// Position is a single integer along that colour's own path:
///
/// * `-1` — in the yard, waiting for a six
/// * `0–50` — on the shared ring, this many steps from its own entry cell
/// * `51–55` — up its own home column
/// * `56` — home
///
/// Storing progress rather than a board square is what makes the rules simple:
/// every colour's journey is the same 57 numbers, and [ringCellFor] converts
/// to a shared square only when two tokens might collide.
class LudoState {
  final List<PlayerId> playerOrder;

  /// Which side of the board each player is on.
  final Map<PlayerId, LudoColour> colours;

  /// playerId -> four token positions.
  final Map<PlayerId, List<int>> tokens;

  final int turnIndex;

  /// The value just rolled and not yet used, or null if the player still has
  /// to roll.
  final int? pendingRoll;

  /// Sixes rolled in a row by the player whose turn it is.
  final int consecutiveSixes;

  /// How many times anybody has rolled this round.
  ///
  /// This is the dice. Together with [seed] it decides every roll in the
  /// round, which is the only way a dice game can live inside a pure engine —
  /// and, more to the point, the only way a client cannot simply announce that
  /// it rolled a six.
  final int rollCount;

  final PlayerId? winnerId;
  final int seed;

  const LudoState({
    required this.playerOrder,
    required this.colours,
    required this.tokens,
    required this.turnIndex,
    required this.consecutiveSixes,
    required this.rollCount,
    required this.seed,
    this.pendingRoll,
    this.winnerId,
  });

  LudoState copyWith({
    Map<PlayerId, List<int>>? tokens,
    int? turnIndex,
    int? consecutiveSixes,
    int? rollCount,
    PlayerId? winnerId,
    int? pendingRoll,
    bool clearRoll = false,
  }) => LudoState(
    playerOrder: playerOrder,
    colours: colours,
    tokens: tokens ?? this.tokens,
    turnIndex: turnIndex ?? this.turnIndex,
    consecutiveSixes: consecutiveSixes ?? this.consecutiveSixes,
    rollCount: rollCount ?? this.rollCount,
    seed: seed,
    pendingRoll: clearRoll ? null : (pendingRoll ?? this.pendingRoll),
    winnerId: winnerId ?? this.winnerId,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];

  bool get isFinished => winnerId != null;

  List<int> tokensOf(PlayerId id) => tokens[id] ?? const [];

  LudoColour colourOf(PlayerId id) => colours[id]!;

  /// Which shared ring square a token is standing on, or null if it is in the
  /// yard or already up its home column.
  ///
  /// This is the only place the four colours' separate paths meet, and so the
  /// only place a capture can happen.
  int? ringCellFor(PlayerId id, int progress) {
    if (progress < 0 || progress >= kRingSteps) return null;
    return (colourOf(id).entryCell + progress) % kRingCells;
  }

  bool isHome(int progress) => progress == kFinish;

  int homeCount(PlayerId id) => tokensOf(id).where(isHome).length;

  /// Everything [id] could legally do with a roll of [dice].
  ///
  /// Returns the token indices that may move. Empty means the turn is over
  /// before it began, which happens often enough — most rolls that are not a
  /// six are useless while your tokens are all in the yard.
  List<int> legalMoves(PlayerId id, int dice) {
    final mine = tokensOf(id);
    final moves = <int>[];

    for (var i = 0; i < mine.length; i++) {
      final at = mine[i];

      if (at == kInYard) {
        // Only a six opens the gate.
        if (dice == 6) moves.add(i);
        continue;
      }
      if (isHome(at)) continue;

      // The home column has to be entered on an exact count. Overshooting is
      // not allowed, so a token one square from home waits for a one.
      if (at + dice <= kFinish) moves.add(i);
    }

    return moves;
  }
}

/// Everything a player can do. Two moves, in strict order: roll, then move.
sealed class LudoMove {
  const LudoMove();
}

/// Throw the dice.
///
/// Note there is no number in this move. The player asks to roll; the engine
/// decides what came up. Anything else and the first thing a bored friend does
/// is edit the packet.
final class RollDice extends LudoMove {
  final PlayerId playerId;
  const RollDice(this.playerId);
}

/// Walk one of your four tokens by whatever you just rolled.
final class MoveToken extends LudoMove {
  final PlayerId playerId;
  final int tokenIndex;
  const MoveToken({required this.playerId, required this.tokenIndex});
}

/// What one player is allowed to know.
///
/// Which, in Ludo, is everything — and that is worth saying out loud rather
/// than pretending otherwise. A Ludo board is face up; there is no hand to
/// hide and no word to keep. Every player's view carries the whole position.
///
/// Rule #3 has not been suspended, it has been satisfied trivially: the view
/// is still built per player by [LudoEngine.viewFor], and the only fields that
/// differ between two players are [yourTurn], [yourColour] and
/// [yourLegalMoves]. If a later variant ever hides something — a face-down
/// card, a secret objective — the seam is already in the right place.
class LudoView {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, LudoColour> colours;
  final Map<PlayerId, List<int>> tokens;

  final PlayerId currentPlayer;
  final bool yourTurn;
  final LudoColour yourColour;

  /// The roll waiting to be used, or null if the current player has yet to
  /// throw.
  final int? pendingRoll;

  /// Which of your tokens the pending roll could move. Computed by the engine
  /// so the board and the rules cannot disagree about what is tappable.
  final List<int> yourLegalMoves;

  final int consecutiveSixes;

  /// How many tokens each player has got home. Public, and the whole
  /// scoreboard of the game.
  final Map<PlayerId, int> homeCounts;

  final PlayerId? winnerId;

  const LudoView({
    required this.playerOrder,
    required this.colours,
    required this.tokens,
    required this.currentPlayer,
    required this.yourTurn,
    required this.yourColour,
    required this.yourLegalMoves,
    required this.consecutiveSixes,
    required this.homeCounts,
    this.pendingRoll,
    this.winnerId,
  });

  /// Ring square for a token, mirroring [LudoState.ringCellFor] so the board
  /// can draw from the view alone.
  int? ringCellFor(PlayerId id, int progress) {
    if (progress < 0 || progress >= kRingSteps) return null;
    return (colours[id]!.entryCell + progress) % kRingCells;
  }
}
