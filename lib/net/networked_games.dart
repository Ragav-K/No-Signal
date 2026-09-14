import 'package:flutter/material.dart';

import '../games/imposter/imposter_engine.dart';
import '../games/imposter/net/imposter_host_screen.dart';
import '../games/ludo/ludo_engine.dart';
import '../games/ludo/net/ludo_host_screen.dart';
import '../games/rummy/net/rummy_host_screen.dart';
import '../games/rummy/rummy_engine.dart';
import '../games/snakes/net/snakes_host_screen.dart';
import '../games/snakes/snakes_engine.dart';
import '../games/tambola/net/tambola_host_screen.dart';
import '../games/tambola/tambola_engine.dart';
import '../games/uno/net/uno_host_screen.dart';
import '../games/uno/uno_engine.dart';
import 'host_session.dart';

/// One game that can be played with a phone each.
///
/// The networked twin of `GameModule`, and it exists for the same reason. The
/// lobby had grown a hand-written button per game — six of them, each with its
/// own copy of the same "needs two more" arithmetic — which is exactly the
/// "adding game #5 means editing game #1" failure rule #5 is there to stop.
/// Now the lobby renders this list and knows nothing about any particular
/// game.
///
/// Not every game is here, and that is deliberate: Charades wants a phone you
/// can wave about, Pictionary wants one screen everybody can see. A game earns
/// its way onto this list by being better with a phone each, not by existing.
class NetworkedGame {
  final String id;
  final String title;

  /// Straight off the engine, so the numbers can never drift from the rules.
  final int minPlayers;
  final int? maxPlayers;

  /// Whether the host is asked to pick a category before dealing.
  final bool usesCategories;
  final bool usesDifficulty;

  /// Builds the host's screen once the room is ready.
  final Widget Function(
    HostSession session,
    int seed,
    String? categoryId,
    String? difficulty,
  )
  buildHost;

  const NetworkedGame({
    required this.id,
    required this.title,
    required this.minPlayers,
    required this.maxPlayers,
    required this.buildHost,
    this.usesCategories = false,
    this.usesDifficulty = false,
  });

  /// Why this game cannot start with [connected] players, or null if it can.
  String? blockedReason(int connected) {
    final short = minPlayers - connected;
    if (short > 0) return 'needs $short more';
    if (maxPlayers != null && connected > maxPlayers!) {
      return 'takes at most $maxPlayers';
    }
    return null;
  }
}

/// Every game playable with a phone each. Adding one is a single entry.
final List<NetworkedGame> kNetworkedGames = [
  NetworkedGame(
    id: 'imposter',
    title: 'Imposter',
    minPlayers: const ImposterEngine().minPlayers,
    maxPlayers: const ImposterEngine().maxPlayers,
    usesCategories: true,
    usesDifficulty: true,
    buildHost: (session, seed, categoryId, difficulty) => ImposterHostScreen(
      session: session,
      seed: seed,
      categoryId: categoryId,
      difficulty: difficulty,
    ),
  ),
  NetworkedGame(
    id: 'uno',
    title: 'UNO',
    minPlayers: const UnoEngine().minPlayers,
    maxPlayers: const UnoEngine().maxPlayers,
    buildHost: (session, seed, _, _) =>
        UnoHostScreen(session: session, seed: seed),
  ),
  NetworkedGame(
    id: 'rummy',
    title: 'Rummy',
    minPlayers: const RummyEngine().minPlayers,
    maxPlayers: const RummyEngine().maxPlayers,
    buildHost: (session, seed, _, _) =>
        RummyHostScreen(session: session, seed: seed),
  ),
  NetworkedGame(
    id: 'ludo',
    title: 'Ludo',
    minPlayers: const LudoEngine().minPlayers,
    maxPlayers: const LudoEngine().maxPlayers,
    buildHost: (session, seed, _, _) =>
        LudoHostScreen(session: session, seed: seed),
  ),
  NetworkedGame(
    id: 'snakes',
    title: 'Snakes and Ladders',
    minPlayers: const SnakesEngine().minPlayers,
    maxPlayers: const SnakesEngine().maxPlayers,
    buildHost: (session, seed, _, _) =>
        SnakesHostScreen(session: session, seed: seed),
  ),
  NetworkedGame(
    id: 'tambola',
    title: 'Tambola',
    minPlayers: const TambolaEngine().minPlayers,
    maxPlayers: const TambolaEngine().maxPlayers,
    buildHost: (session, seed, _, _) =>
        TambolaHostScreen(session: session, seed: seed),
  ),
];
