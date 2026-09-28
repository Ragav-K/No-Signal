// PURE DART. No Flutter imports.
import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'go_fish_state.dart';

/// The rules of Go Fish. See the house-rules doc comment on [GoFishState] for
/// the decisions (hand size, "go again" on a correct catch, book scoring,
/// end-of-game detection) — this class just implements them.
///
/// Every function here is pure, following the same discipline as
/// [UnoEngine]-style engines elsewhere in this codebase: the host and the
/// pass-and-play screen share the exact same logic.
class GoFishEngine implements GameEngine<GoFishState, AskForRank, GoFishView> {
  const GoFishEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 6;

  @override
  GoFishState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Go Fish needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Go Fish takes at most $maxPlayers players, got ${setup.playerCount}',
      );
    }

    final deck = shuffledDeck(setup.seed);
    final order = setup.players.map((p) => p.id).toList();
    final handSize = handSizeFor(order.length);

    final hands = <PlayerId, List<GoFishCard>>{for (final id in order) id: []};
    for (var i = 0; i < handSize; i++) {
      for (final id in order) {
        hands[id]!.add(deck.removeLast());
      }
    }

    var state = GoFishState(
      playerOrder: order,
      hands: hands,
      drawPile: deck,
      books: {for (final id in order) id: []},
      turnIndex: 0,
      phase: GoFishPhase.playing,
      winnerIds: const [],
      seed: setup.seed,
    );

    // A dealt hand can already contain a complete book (four of a kind dealt
    // straight out). Lay those down before play starts, same as you would at
    // a real table sorting your hand.
    state = _layDownBooks(state, order);
    state = _refillEmptyHands(state, order);
    return _checkEnd(state);
  }

  @override
  MoveOutcome<GoFishState> applyMove(GoFishState state, AskForRank move) =>
      _ask(state, move);

  MoveOutcome<GoFishState> _ask(GoFishState state, AskForRank move) {
    if (state.phase != GoFishPhase.playing) {
      return const MoveRejected('The round is over');
    }
    if (move.playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (move.targetPlayerId == move.playerId) {
      return const MoveRejected('You cannot ask yourself');
    }
    if (!state.playerOrder.contains(move.targetPlayerId)) {
      return const MoveRejected('No such player');
    }
    if (!state.handOf(move.playerId).any((c) => c.rank == move.rank)) {
      return MoveRejected(
        'You must hold at least one ${move.rank.label} to ask for it',
      );
    }

    final asker = move.playerId;
    final target = move.targetPlayerId;

    final targetHand = [...state.handOf(target)];
    final matches = targetHand.where((c) => c.rank == move.rank).toList();

    if (matches.isNotEmpty) {
      // A hit: every card of that rank changes hands, and the asker goes
      // again.
      targetHand.removeWhere((c) => c.rank == move.rank);
      final askerHand = [...state.handOf(asker), ...matches];

      var next = state.copyWith(
        hands: {...state.hands, asker: askerHand, target: targetHand},
      );
      next = _layDownBooks(next, [asker]);
      next = _refillEmptyHands(next, [asker]);
      next = next.copyWith(
        lastResult: GoFishAskResult(
          askerId: asker,
          targetId: target,
          rank: move.rank,
          hit: true,
          cardsTransferred: matches.length,
          caughtOnFish: false,
        ),
      );
      // Turn stays with the asker.
      return MoveAccepted(_checkEnd(next));
    }

    // A miss: go fish.
    final drawPile = [...state.drawPile];
    GoFishCard? drawn;
    if (drawPile.isNotEmpty) {
      drawn = drawPile.removeLast();
    }

    final askerHand = [...state.handOf(asker)];
    if (drawn != null) askerHand.add(drawn);

    final caughtOnFish = drawn != null && drawn.rank == move.rank;

    var next = state.copyWith(
      hands: {...state.hands, asker: askerHand},
      drawPile: drawPile,
    );
    next = _layDownBooks(next, [asker]);
    next = next.copyWith(
      lastResult: GoFishAskResult(
        askerId: asker,
        targetId: target,
        rank: move.rank,
        hit: false,
        cardsTransferred: 0,
        caughtOnFish: caughtOnFish,
      ),
    );

    if (!caughtOnFish) {
      // Turn passes, skipping to the next player able to sit at the wheel —
      // there is only ever one "next", so this is simply turnIndex + 1.
      next = next.copyWith(
        turnIndex: (state.turnIndex + 1) % state.playerOrder.length,
      );
    }
    // else: caught what they fished for, so the same player goes again.

    next = _refillEmptyHands(next, [next.currentPlayer]);

    return MoveAccepted(_checkEnd(next));
  }

  // --- Books ------------------------------------------------------------

  /// Detects and lays down any completed books for [playerIds], removing the
  /// four matching cards from each hand as it goes.
  GoFishState _layDownBooks(GoFishState state, Iterable<PlayerId> playerIds) {
    var hands = state.hands;
    var books = state.books;

    for (final id in playerIds) {
      final hand = hands[id] ?? const [];
      final byRank = <GoFishRank, int>{};
      for (final c in hand) {
        byRank[c.rank] = (byRank[c.rank] ?? 0) + 1;
      }
      final completed = [
        for (final entry in byRank.entries)
          if (entry.value == 4) entry.key,
      ];
      if (completed.isEmpty) continue;

      hands = {
        ...hands,
        id: [
          for (final c in hand)
            if (!completed.contains(c.rank)) c,
        ],
      };
      books = {
        ...books,
        id: [...books[id] ?? const [], ...completed],
      };
    }

    return state.copyWith(hands: hands, books: books);
  }

  /// Deals a fresh hand to players who have run out of cards while the pond
  /// still contains cards. Without this, laying down a player's final book
  /// can leave the round in `playing` with no legal move for that player.
  ///
  /// A refill can itself contain a complete book, so keep laying down and
  /// refilling until the player has something to ask with or the pile is dry.
  GoFishState _refillEmptyHands(
    GoFishState state,
    Iterable<PlayerId> playerIds,
  ) {
    var next = state;
    final refillSize = handSizeFor(state.playerOrder.length);

    for (final id in playerIds.toSet()) {
      while (next.handOf(id).isEmpty && next.drawPile.isNotEmpty) {
        final pile = [...next.drawPile];
        final hand = <GoFishCard>[];
        while (hand.length < refillSize && pile.isNotEmpty) {
          hand.add(pile.removeLast());
        }
        next = next.copyWith(hands: {...next.hands, id: hand}, drawPile: pile);
        next = _layDownBooks(next, [id]);
      }
    }

    return next;
  }

  // --- End of game --------------------------------------------------------

  GoFishState _checkEnd(GoFishState state) {
    if (state.allBooksClaimed) {
      return state.copyWith(
        phase: GoFishPhase.finished,
        winnerIds: _winners(state),
      );
    }

    if (state.drawPile.isEmpty) {
      // The round can continue as long as *somebody* whose turn it is could
      // make a legal ask. If the current player holds nothing to ask with —
      // and the deck is dry, so they cannot draw their way into a rank
      // either — the round is over.
      if (state.askableRanksFor(state.currentPlayer).isEmpty) {
        return state.copyWith(
          phase: GoFishPhase.finished,
          winnerIds: _winners(state),
        );
      }
    }

    return state;
  }

  List<PlayerId> _winners(GoFishState state) {
    final best = state.playerOrder
        .map((id) => state.bookCountOf(id))
        .fold(0, (a, b) => a > b ? a : b);
    return [
      for (final id in state.playerOrder)
        if (state.bookCountOf(id) == best) id,
    ];
  }

  // --- Rule #3 -----------------------------------------------------------

  @override
  GoFishView viewFor(GoFishState state, PlayerId viewer) {
    final finished = state.phase == GoFishPhase.finished;

    return GoFishView(
      phase: state.phase,
      yourHand: List.unmodifiable(state.handOf(viewer)),
      askableRanks: viewer == state.currentPlayer
          ? state.askableRanksFor(viewer)
          : const [],
      currentPlayer: state.currentPlayer,
      yourTurn: viewer == state.currentPlayer,
      handCounts: {
        for (final id in state.playerOrder) id: state.handOf(id).length,
      },
      books: {
        for (final id in state.playerOrder)
          id: List.unmodifiable(state.booksOf(id)),
      },
      playerOrder: List.unmodifiable(state.playerOrder),
      drawPileCount: state.drawPile.length,
      lastResult: state.lastResult,
      winnerIds: finished ? state.winnerIds : null,
    );
  }

  @override
  bool isComplete(GoFishState state) => state.phase == GoFishPhase.finished;

  /// One point per book. Simple and matches how the game is scored at a real
  /// table — nobody weights a book of kings over a book of twos.
  @override
  Map<PlayerId, int> roundScores(GoFishState state) => {
    for (final id in state.playerOrder) id: state.bookCountOf(id),
  };

  /// Every ask names its own asker, so authority is exactly that player.
  @override
  MoveAuthority authorityOf(GoFishState state, AskForRank move) =>
      AuthoredBy(move.playerId);

  // --- Wire format ---------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(AskForRank move) => {
    'type': 'ask',
    'playerId': move.playerId,
    'targetPlayerId': move.targetPlayerId,
    'rank': move.rank.name,
  };

  @override
  AskForRank moveFromJson(Map<String, Object?> json) => switch (json['type']
      as String?) {
    'ask' => AskForRank(
      playerId: json['playerId']! as PlayerId,
      targetPlayerId: json['targetPlayerId']! as PlayerId,
      rank: GoFishRank.values.byName(json['rank']! as String),
    ),
    final unknown => throw ArgumentError('Unknown Go Fish move type: $unknown'),
  };

  @override
  Map<String, Object?> viewToJson(GoFishView view) => {
    'phase': view.phase.name,
    'yourHand': [for (final c in view.yourHand) c.toJson()],
    'askableRanks': [for (final r in view.askableRanks) r.name],
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'handCounts': view.handCounts,
    'books': {
      for (final entry in view.books.entries)
        entry.key: [for (final r in entry.value) r.name],
    },
    'playerOrder': view.playerOrder,
    'drawPileCount': view.drawPileCount,
    'lastResult': view.lastResult?.toJson(),
    'winnerIds': view.winnerIds,
  };

  @override
  GoFishView viewFromJson(Map<String, Object?> json) => GoFishView(
    phase: GoFishPhase.values.byName(json['phase']! as String),
    yourHand: [
      for (final c in json['yourHand']! as List)
        GoFishCard.fromJson((c as Map).cast<String, Object?>()),
    ],
    askableRanks: [
      for (final r in json['askableRanks']! as List)
        GoFishRank.values.byName(r as String),
    ],
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    handCounts: (json['handCounts']! as Map).cast<PlayerId, int>(),
    books: {
      for (final entry
          in (json['books']! as Map).cast<String, Object?>().entries)
        entry.key: [
          for (final r in entry.value! as List)
            GoFishRank.values.byName(r as String),
        ],
    },
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    drawPileCount: json['drawPileCount']! as int,
    lastResult: json['lastResult'] == null
        ? null
        : GoFishAskResult.fromJson(
            (json['lastResult']! as Map).cast<String, Object?>(),
          ),
    winnerIds: (json['winnerIds'] as List?)?.cast<PlayerId>(),
  );
}
