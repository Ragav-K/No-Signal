// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum WavelengthPhase {
  /// The clue-giver alone sees the target and thinks of a clue.
  clue,

  /// The clue has been said out loud; the group argues and moves the dial
  /// together.
  guessing,

  result,
}

/// The complete truth about a round.
///
/// The only genuinely cooperative game in the pack: there is no winner, only a
/// score the whole table shares. That changes the social shape completely —
/// people help each other instead of bluffing, which is a useful break halfway
/// through an evening of accusing your friends.
class WavelengthState {
  final List<PlayerId> playerOrder;

  final String leftPole;
  final String rightPole;

  /// Where the target actually is, 0–100.
  final int target;

  final PlayerId clueGiverId;

  /// Where the group put the dial. Null until they commit.
  final int? guess;

  final WavelengthPhase phase;

  const WavelengthState({
    required this.playerOrder,
    required this.leftPole,
    required this.rightPole,
    required this.target,
    required this.clueGiverId,
    required this.phase,
    this.guess,
  });

  /// Scoring bands, by distance from the target.
  ///
  /// Generous on purpose. A cooperative game that usually scores zero stops
  /// being cooperative and starts being an argument about whose fault it was.
  static const kBullseyeWithin = 5;
  static const kCloseWithin = 12;
  static const kNearWithin = 22;

  WavelengthState copyWith({int? guess, WavelengthPhase? phase}) =>
      WavelengthState(
        playerOrder: playerOrder,
        leftPole: leftPole,
        rightPole: rightPole,
        target: target,
        clueGiverId: clueGiverId,
        guess: guess ?? this.guess,
        phase: phase ?? this.phase,
      );

  bool isClueGiver(PlayerId id) => id == clueGiverId;

  /// Null for everyone but the clue-giver.
  int? targetFor(PlayerId id) => isClueGiver(id) ? target : null;

  int? get distance => guess == null ? null : (guess! - target).abs();

  /// Points the whole table earns. Zero is a real outcome.
  int get band {
    final d = distance;
    if (d == null) return 0;
    if (d <= kBullseyeWithin) return 4;
    if (d <= kCloseWithin) return 3;
    if (d <= kNearWithin) return 2;
    return 0;
  }
}

sealed class WavelengthMove {
  const WavelengthMove();
}

/// The clue-giver has said their clue out loud. The app never stores it — a
/// typed clue would let the group re-read and over-analyse a single word,
/// which is not how the game is played round a table.
final class ClueGiven extends WavelengthMove {
  const ClueGiven();
}

/// The group commits the dial.
final class SubmitGuess extends WavelengthMove {
  final int position;
  const SubmitGuess(this.position);
}

class WavelengthView {
  final WavelengthPhase phase;
  final String leftPole;
  final String rightPole;

  /// Only the clue-giver, and only before the reveal.
  final int? target;

  final PlayerId clueGiverId;
  final bool youAreClueGiver;
  final int? guess;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final int? revealedTarget;
  final int? distance;
  final int? band;

  const WavelengthView({
    required this.phase,
    required this.leftPole,
    required this.rightPole,
    required this.clueGiverId,
    required this.youAreClueGiver,
    required this.totalPlayers,
    this.target,
    this.guess,
    this.revealedTarget,
    this.distance,
    this.band,
  });
}
