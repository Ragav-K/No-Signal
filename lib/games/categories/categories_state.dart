// PURE DART. No Flutter imports.
import '../../core/player.dart';

enum CategoriesPhase {
  /// Letter and categories are on screen, timer running, everyone writing.
  writing,

  /// Answers read aloud; the app tallies what the group accepted.
  scoring,

  result,
}

/// The complete truth about a round.
///
/// Public throughout — the letter and the categories are on the table for
/// everyone. The only thing the app tracks privately is nothing at all.
class CategoriesState {
  final List<PlayerId> playerOrder;

  /// The round's letter. Every answer must start with it.
  final String letter;

  /// The five prompts, drawn without repeats.
  final List<String> categories;

  /// Accepted answers per player, filled in during scoring.
  ///
  /// The group decides what counts — "is *Sprite* a drink starting with S?"
  /// is a table argument, not something an app should rule on. The app records
  /// the verdict.
  final Map<PlayerId, int> accepted;

  final CategoriesPhase phase;

  const CategoriesState({
    required this.playerOrder,
    required this.letter,
    required this.categories,
    required this.accepted,
    required this.phase,
  });

  /// Five prompts is the standard round: enough that a bad category doesn't
  /// ruin it, few enough to score aloud without the group losing interest.
  static const kCategoryCount = 5;

  CategoriesState copyWith({
    Map<PlayerId, int>? accepted,
    CategoriesPhase? phase,
  }) => CategoriesState(
    playerOrder: playerOrder,
    letter: letter,
    categories: categories,
    accepted: accepted ?? this.accepted,
    phase: phase ?? this.phase,
  );

  int acceptedBy(PlayerId id) => accepted[id] ?? 0;

  /// Whether every player has had their answers counted.
  bool get everyoneScored =>
      playerOrder.every((id) => accepted.containsKey(id));

  int get topScore =>
      playerOrder.map(acceptedBy).fold(0, (a, b) => b > a ? b : a);

  List<PlayerId> get winners =>
      playerOrder.where((id) => acceptedBy(id) == topScore).toList();
}

sealed class CategoriesMove {
  const CategoriesMove();
}

/// Time is up (or the group gave up early) — start reading answers out.
final class StartScoring extends CategoriesMove {
  const StartScoring();
}

/// Record how many of a player's five answers the group accepted.
final class RecordScore extends CategoriesMove {
  final PlayerId playerId;
  final int accepted;
  const RecordScore({required this.playerId, required this.accepted});
}

final class FinishRound extends CategoriesMove {
  const FinishRound();
}

class CategoriesView {
  final CategoriesPhase phase;
  final String letter;
  final List<String> categories;
  final Map<PlayerId, int> accepted;
  final bool everyoneScored;
  final int categoryCount;
  final int totalPlayers;

  // --- Only populated once phase == result ---
  final List<PlayerId>? winners;

  const CategoriesView({
    required this.phase,
    required this.letter,
    required this.categories,
    required this.accepted,
    required this.everyoneScored,
    required this.categoryCount,
    required this.totalPlayers,
    this.winners,
  });
}
