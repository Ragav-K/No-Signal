// PURE DART. No Flutter imports.
import '../../core/player.dart';

/// The last square. Land on it exactly.
const kLastSquare = 100;

/// Waiting to start, off the board.
const kOffBoard = 0;

/// Three sixes in a row and the turn is gone, as in Ludo.
const kMaxSixes = 3;

/// The board everybody grew up with.
///
/// Nine ladders and ten snakes, in the arrangement printed on the back of
/// every cardboard box: the long climb from 28 to 84, and the ruinous 98 to 78
/// three squares from the end.
const kLadders = <int, int>{
  1: 38,
  4: 14,
  9: 31,
  21: 42,
  28: 84,
  36: 44,
  51: 67,
  71: 91,
  80: 100,
};

const kSnakes = <int, int>{
  16: 6,
  47: 26,
  49: 11,
  56: 53,
  62: 19,
  64: 60,
  87: 24,
  93: 73,
  95: 75,
  98: 78,
};

/// Where a square sends you, or the square itself if it is an ordinary one.
int slideFrom(int square) => kLadders[square] ?? kSnakes[square] ?? square;

/// What happened on the last throw. Purely so the screen can say something
/// more useful than the new number.
enum SlideKind { none, ladder, snake, blocked }

class SnakesState {
  final List<PlayerId> playerOrder;

  /// 0 while a player is still off the board, then 1–100.
  final Map<PlayerId, int> positions;

  final int turnIndex;
  final int consecutiveSixes;

  /// The dice, exactly as in Ludo: seed plus a counter, so the roll is a pure
  /// function of the state and there is no number for a client to invent.
  final int rollCount;
  final int seed;

  // --- The last throw, for the screen to narrate ---
  final int? lastRoll;
  final PlayerId? lastMover;
  final int lastFrom;
  final int lastTo;
  final SlideKind lastSlide;

  final PlayerId? winnerId;

  const SnakesState({
    required this.playerOrder,
    required this.positions,
    required this.turnIndex,
    required this.consecutiveSixes,
    required this.rollCount,
    required this.seed,
    required this.lastFrom,
    required this.lastTo,
    required this.lastSlide,
    this.lastRoll,
    this.lastMover,
    this.winnerId,
  });

  SnakesState copyWith({
    Map<PlayerId, int>? positions,
    int? turnIndex,
    int? consecutiveSixes,
    int? rollCount,
    int? lastRoll,
    PlayerId? lastMover,
    int? lastFrom,
    int? lastTo,
    SlideKind? lastSlide,
    PlayerId? winnerId,
  }) => SnakesState(
    playerOrder: playerOrder,
    positions: positions ?? this.positions,
    turnIndex: turnIndex ?? this.turnIndex,
    consecutiveSixes: consecutiveSixes ?? this.consecutiveSixes,
    rollCount: rollCount ?? this.rollCount,
    seed: seed,
    lastRoll: lastRoll ?? this.lastRoll,
    lastMover: lastMover ?? this.lastMover,
    lastFrom: lastFrom ?? this.lastFrom,
    lastTo: lastTo ?? this.lastTo,
    lastSlide: lastSlide ?? this.lastSlide,
    winnerId: winnerId ?? this.winnerId,
  );

  PlayerId get currentPlayer => playerOrder[turnIndex];
  bool get isFinished => winnerId != null;
  int positionOf(PlayerId id) => positions[id] ?? kOffBoard;
}

/// The only move there is.
///
/// Snakes and Ladders has no decisions in it at all — you throw, and the board
/// does the rest. So rolling and moving are one move rather than two: there is
/// nothing to choose in between, and splitting them would invent a decision
/// the game does not have.
sealed class SnakesMove {
  const SnakesMove();
}

final class Throw extends SnakesMove {
  final PlayerId playerId;
  const Throw(this.playerId);
}

/// What one player is allowed to know — which, as in Ludo, is the whole board.
class SnakesView {
  final List<PlayerId> playerOrder;
  final Map<PlayerId, int> positions;

  final PlayerId currentPlayer;
  final bool yourTurn;

  final int? lastRoll;
  final PlayerId? lastMover;
  final int lastFrom;
  final int lastTo;
  final SlideKind lastSlide;

  final int consecutiveSixes;
  final PlayerId? winnerId;

  const SnakesView({
    required this.playerOrder,
    required this.positions,
    required this.currentPlayer,
    required this.yourTurn,
    required this.lastFrom,
    required this.lastTo,
    required this.lastSlide,
    required this.consecutiveSixes,
    this.lastRoll,
    this.lastMover,
    this.winnerId,
  });
}
