// PURE DART. No Flutter imports.
import 'player.dart';

/// Everything an engine needs to deal a fresh round.
///
/// Note the [seed]. Anything random in a game — who's the imposter, who gives
/// the first clue, which word is drawn — must come from a seeded generator,
/// never from a bare `Random()`. Two reasons:
///
///  1. Tests. A round is only assertable if you can replay it exactly.
///  2. Step 8. When play goes networked, the host deals and the seed becomes
///     part of the state it distributes. Unseeded randomness would mean the
///     host and a rejoining client could disagree about the world.
class GameSetup {
  final List<Player> players;

  /// Optional category chosen on the picker screen, e.g. 'animals'.
  /// Null means "engine picks" / "not applicable to this game".
  final String? categoryId;

  /// Optional difficulty filter, e.g. 'easy'. Wired up properly in Step 6.
  final String? difficulty;

  final int seed;

  const GameSetup({
    required this.players,
    required this.seed,
    this.categoryId,
    this.difficulty,
  });

  int get playerCount => players.length;
}
