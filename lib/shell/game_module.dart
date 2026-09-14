import 'package:flutter/widgets.dart';

import '../core/player.dart';

/// How a game announces itself to the shell.
///
/// This is architecture rule #5. A game is a value registered in a list, not a
/// branch in a switch statement somewhere. The shell knows only what's in this
/// class: enough to draw a tile on the home screen, enforce a player count, and
/// hand control over when tapped. It has no idea what Imposter *is*.
///
/// The test of whether this holds: adding game #5 should mean adding one file
/// and one line in the registry. Nothing else in the app should change.
class GameModule {
  /// Stable key. Persisted in preferences, so don't rename it casually.
  final String id;

  final String title;

  /// One line shown under the title on the home screen.
  final String tagline;

  final IconData icon;

  /// The game's tile colour in the Sticker theme — see [AppTheme]'s
  /// `hue*` constants. A category picks one of five hues (cards, talking,
  /// board, secrets, classic); a game does not invent its own. That keeps
  /// the home screen's colour meaningful — a glance at a tile's colour tells
  /// you roughly what kind of evening it is — instead of eighteen-and-
  /// counting arbitrary choices.
  final Color color;

  /// Enforced by the home screen — a game with too few players is shown
  /// greyed out with a reason, not hidden. Hiding it just makes people think
  /// the app is broken.
  final int minPlayers;
  final int? maxPlayers;

  /// Whether to show the category picker before launching.
  final bool usesCategories;

  /// Whether the picker should also offer easy / medium / hard.
  ///
  /// Added in Step 4. Only the guess-the-secret games care: Imposter's decoy
  /// pairs and Spyfall's locations aren't meaningfully rankable by difficulty,
  /// so offering the control there would be a lie.
  final bool usesDifficulty;

  /// Builds the game's root screen. The shell calls this and gets out of the way.
  ///
  /// Dart note: `Widget Function(...)` is a function *type* used as a field
  /// type — the same idea as a callback prop in React. The game supplies a
  /// builder rather than a widget instance so the widget is constructed fresh
  /// on each launch, with the round's arguments.
  final Widget Function(BuildContext context, GameLaunchArgs args) build;

  const GameModule({
    required this.id,
    required this.title,
    required this.tagline,
    required this.icon,
    required this.color,
    required this.minPlayers,
    required this.build,
    this.maxPlayers,
    this.usesCategories = false,
    this.usesDifficulty = false,
  });

  /// Why this game can't start right now, or null if it can.
  String? blockedReason(int playerCount) {
    if (playerCount < minPlayers) {
      final needed = minPlayers - playerCount;
      return 'Needs $minPlayers+ players — add $needed more';
    }
    if (maxPlayers != null && playerCount > maxPlayers!) {
      return 'Too many players — max $maxPlayers';
    }
    return null;
  }
}

/// What the shell hands a game at launch.
class GameLaunchArgs {
  final List<Player> players;
  final String? categoryId;

  /// 'easy' | 'medium' | 'hard', or null for "any".
  final String? difficulty;

  final int seed;

  const GameLaunchArgs({
    required this.players,
    required this.seed,
    this.categoryId,
    this.difficulty,
  });
}
