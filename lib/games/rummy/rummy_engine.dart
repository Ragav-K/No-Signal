// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'rummy_cards.dart';
import 'rummy_melds.dart';
import 'rummy_state.dart';

/// The rules of 13-card Indian rummy.
///
/// House rules, written down so nobody argues:
///
///  * **Two decks and two printed jokers.** One card is turned at the start
///    and its rank is wild in every suit. If a printed joker turns up, only
///    the printed jokers are wild and everyone has a harder round.
///  * **Draw one, discard one.** From the face-down deck or the open pile.
///  * **You may not throw back the card you just took off the open pile.**
///    Without that, two players opposite each other can stall all night.
///  * **A wrong declaration is refused, not punished.** The real game costs
///    you eighty points for miscounting. Here the engine says what is wrong
///    with the arrangement and you carry on. Friends, not a casino.
///  * **No dropping.** Once you are dealt in, you play the round out.
///
/// Everything here is pure, and all the hard thinking lives next door in
/// `rummy_melds.dart` — this file is the turn order around it.
class RummyEngine implements GameEngine<RummyState, RummyMove, RummyView> {
  const RummyEngine();

  @override
  int get minPlayers => 2;

  /// Six is the practical limit: thirteen each plus a working draw pile is
  /// about all two decks will carry.
  @override
  int? get maxPlayers => 6;

  static const kHandSize = 13;

  @override
  RummyState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Rummy needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Rummy takes at most $maxPlayers players, got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final deck = buildRummyDeck()..shuffle(rng);

    final order = setup.players.map((p) => p.id).toList();
    final hands = <PlayerId, List<RummyCard>>{for (final id in order) id: []};

    for (var i = 0; i < kHandSize; i++) {
      for (final id in order) {
        hands[id]!.add(deck.removeLast());
      }
    }

    // The wild card. A printed joker here means nothing else is wild.
    final wildCard = deck.removeLast();
    final wildRank = switch (wildCard) {
      PrintedJoker() => null,
      SuitedCard(:final rank) => rank,
    };

    // One card starts the open pile so the first player has a choice to make.
    final open = deck.removeLast();

    return RummyState(
      playerOrder: order,
      hands: hands,
      drawPile: deck,
      openPile: [open],
      wildCard: wildCard,
      wildRank: wildRank,
      turnIndex: 0,
      hasDrawn: false,
      phase: RummyPhase.playing,
      reshuffleCount: 0,
      seed: setup.seed,
    );
  }

  @override
  MoveOutcome<RummyState> applyMove(RummyState state, RummyMove move) =>
      switch (move) {
        DrawFromDeck(:final playerId) => _drawDeck(state, playerId),
        DrawFromOpen(:final playerId) => _drawOpen(state, playerId),
        Discard() => _discard(state, move),
        Declare() => _declare(state, move),
      };

  // --- Drawing -----------------------------------------------------------

  MoveOutcome<RummyState> _drawDeck(RummyState state, PlayerId playerId) {
    final blocked = _checkTurn(state, playerId, wantDrawn: false);
    if (blocked != null) return blocked;

    final piles = _Piles(
      [...state.drawPile],
      [...state.openPile],
      state.reshuffleCount,
      state.seed,
    );
    final card = piles.take();
    if (card == null) {
      return const MoveRejected('No cards left to draw');
    }

    return MoveAccepted(
      state.copyWith(
        hands: {
          ...state.hands,
          playerId: [...state.handOf(playerId), card],
        },
        drawPile: piles.draw,
        openPile: piles.open,
        reshuffleCount: piles.reshuffles,
        hasDrawn: true,
        // Taken from the deck, so nobody knows what it was and you may throw
        // it straight back if you like.
        clearJustTaken: true,
      ),
    );
  }

  MoveOutcome<RummyState> _drawOpen(RummyState state, PlayerId playerId) {
    final blocked = _checkTurn(state, playerId, wantDrawn: false);
    if (blocked != null) return blocked;

    if (state.openPile.isEmpty) {
      return const MoveRejected('The open pile is empty');
    }

    final open = [...state.openPile];
    final card = open.removeLast();
    final hand = [...state.handOf(playerId), card];

    return MoveAccepted(
      state.copyWith(
        hands: {...state.hands, playerId: hand},
        openPile: open,
        hasDrawn: true,
        justTakenIndex: hand.length - 1,
      ),
    );
  }

  // --- Discarding --------------------------------------------------------

  MoveOutcome<RummyState> _discard(RummyState state, Discard move) {
    final blocked = _checkTurn(state, move.playerId, wantDrawn: true);
    if (blocked != null) return blocked;

    final hand = state.handOf(move.playerId);
    if (move.handIndex < 0 || move.handIndex >= hand.length) {
      return MoveRejected('No card at position ${move.handIndex}');
    }
    if (move.handIndex == state.justTakenIndex) {
      return const MoveRejected(
        'You cannot throw back the card you just picked up',
      );
    }

    final newHand = [...hand]..removeAt(move.handIndex);

    return MoveAccepted(
      state.copyWith(
        hands: {...state.hands, move.playerId: newHand},
        openPile: [...state.openPile, hand[move.handIndex]],
        turnIndex: (state.turnIndex + 1) % state.playerOrder.length,
        hasDrawn: false,
        clearJustTaken: true,
      ),
    );
  }

  // --- Declaring ---------------------------------------------------------

  MoveOutcome<RummyState> _declare(RummyState state, Declare move) {
    final blocked = _checkTurn(state, move.playerId, wantDrawn: true);
    if (blocked != null) return blocked;

    final hand = state.handOf(move.playerId);

    if (move.discardIndex < 0 || move.discardIndex >= hand.length) {
      return MoveRejected('No card at position ${move.discardIndex}');
    }
    if (move.discardIndex == state.justTakenIndex) {
      return const MoveRejected(
        'You cannot throw back the card you just picked up',
      );
    }

    // Every card exactly once, and no card invented. Checked before the melds
    // so a mis-built arrangement gets a clear answer rather than a confusing
    // one about groups.
    final seen = <int>{};
    for (final group in move.groups) {
      for (final index in group) {
        if (index < 0 || index >= hand.length) {
          return MoveRejected('No card at position $index');
        }
        if (index == move.discardIndex) {
          return const MoveRejected(
            'The card you are throwing cannot also be in a group',
          );
        }
        if (!seen.add(index)) {
          return const MoveRejected('The same card is in two groups');
        }
      }
    }
    if (seen.length != hand.length - 1) {
      return MoveRejected(
        'All ${hand.length - 1} cards have to be in a group '
        '(${seen.length} are)',
      );
    }

    final groups = [
      for (final group in move.groups) [for (final i in group) hand[i]],
    ];

    final result = checkDeclaration(groups, state.wildRank);
    if (!result.valid) {
      // Refused with the reason, and nothing changes. Under the real rules
      // this would cost eighty points; see the note at the top of the class.
      return MoveRejected(result.reason!);
    }

    return MoveAccepted(
      state.copyWith(
        hands: {...state.hands, move.playerId: const []},
        openPile: [...state.openPile, hand[move.discardIndex]],
        phase: RummyPhase.finished,
        winnerId: move.playerId,
        winningGroups: groups,
        hasDrawn: false,
        clearJustTaken: true,
      ),
    );
  }

  /// The three things every move has in common.
  MoveOutcome<RummyState>? _checkTurn(
    RummyState state,
    PlayerId playerId, {
    required bool wantDrawn,
  }) {
    if (state.phase != RummyPhase.playing) {
      return const MoveRejected('The round is over');
    }
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (state.hasDrawn != wantDrawn) {
      return MoveRejected(
        wantDrawn ? 'Pick up a card first' : 'You have already picked up',
      );
    }
    return null;
  }

  // --- Rule #3 -----------------------------------------------------------

  @override
  RummyView viewFor(RummyState state, PlayerId viewer) {
    final finished = state.phase == RummyPhase.finished;

    return RummyView(
      phase: state.phase,
      yourHand: List.unmodifiable(state.handOf(viewer)),
      wildCard: state.wildCard,
      wildRank: state.wildRank,
      openTop: state.openTop,
      drawPileCount: state.drawPile.length,
      openPileCount: state.openPile.length,
      currentPlayer: state.currentPlayer,
      yourTurn: viewer == state.currentPlayer,
      hasDrawn: state.hasDrawn && viewer == state.currentPlayer,
      // Only the player who took it needs to know, and telling anybody else
      // would be telling them something about a hand that is not theirs.
      justTakenIndex: viewer == state.currentPlayer
          ? state.justTakenIndex
          : null,
      handCounts: {
        for (final id in state.playerOrder) id: state.handOf(id).length,
      },
      playerOrder: List.unmodifiable(state.playerOrder),
      winnerId: state.winnerId,
      winningGroups: state.winningGroups,
      deadwood: finished ? _deadwood(state) : null,
    );
  }

  Map<PlayerId, int> _deadwood(RummyState state) => {
    for (final id in state.playerOrder)
      id: id == state.winnerId
          ? 0
          : bestDeadwood(state.handOf(id), state.wildRank),
  };

  @override
  bool isComplete(RummyState state) => state.phase == RummyPhase.finished;

  /// The winner collects what everybody else was caught holding.
  ///
  /// Rummy is normally scored the other way round — losers accumulate points
  /// and low is good. This app's scoreboard sorts descending and every other
  /// game awards the winner, so flipping it here keeps one meaning of "points"
  /// across the whole session rather than one game reading backwards.
  @override
  Map<PlayerId, int> roundScores(RummyState state) {
    if (state.phase != RummyPhase.finished || state.winnerId == null) {
      return {for (final id in state.playerOrder) id: 0};
    }

    final owed = _deadwood(state);
    final total = owed.values.fold(0, (a, b) => a + b);

    return {
      for (final id in state.playerOrder) id: id == state.winnerId ? total : 0,
    };
  }

  /// Every rummy move belongs to one person, exactly as in UNO.
  ///
  /// A forged [Declare] would be the worst of the lot: it ends the round and
  /// hands somebody else the points.
  @override
  MoveAuthority authorityOf(RummyState state, RummyMove move) => switch (move) {
    DrawFromDeck(:final playerId) => AuthoredBy(playerId),
    DrawFromOpen(:final playerId) => AuthoredBy(playerId),
    Discard(:final playerId) => AuthoredBy(playerId),
    Declare(:final playerId) => AuthoredBy(playerId),
  };

  // --- Wire format --------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(RummyMove move) => switch (move) {
    DrawFromDeck(:final playerId) => {'type': 'drawDeck', 'playerId': playerId},
    DrawFromOpen(:final playerId) => {'type': 'drawOpen', 'playerId': playerId},
    Discard(:final playerId, :final handIndex) => {
      'type': 'discard',
      'playerId': playerId,
      'handIndex': handIndex,
    },
    Declare(:final playerId, :final discardIndex, :final groups) => {
      'type': 'declare',
      'playerId': playerId,
      'discardIndex': discardIndex,
      'groups': groups,
    },
  };

  @override
  RummyMove moveFromJson(Map<String, Object?> json) => switch (json['type']
      as String?) {
    'drawDeck' => DrawFromDeck(json['playerId']! as PlayerId),
    'drawOpen' => DrawFromOpen(json['playerId']! as PlayerId),
    'discard' => Discard(
      playerId: json['playerId']! as PlayerId,
      handIndex: json['handIndex']! as int,
    ),
    'declare' => Declare(
      playerId: json['playerId']! as PlayerId,
      discardIndex: json['discardIndex']! as int,
      groups: [
        for (final g in json['groups']! as List) (g as List).cast<int>(),
      ],
    ),
    final unknown => throw ArgumentError('Unknown Rummy move type: $unknown'),
  };

  @override
  Map<String, Object?> viewToJson(RummyView view) => {
    'phase': view.phase.name,
    'yourHand': [for (final c in view.yourHand) c.toJson()],
    'wildCard': view.wildCard.toJson(),
    'wildRank': view.wildRank?.name,
    'openTop': view.openTop?.toJson(),
    'drawPileCount': view.drawPileCount,
    'openPileCount': view.openPileCount,
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'hasDrawn': view.hasDrawn,
    'justTakenIndex': view.justTakenIndex,
    'handCounts': view.handCounts,
    'playerOrder': view.playerOrder,
    'winnerId': view.winnerId,
    'winningGroups': view.winningGroups == null
        ? null
        : [
            for (final g in view.winningGroups!)
              [for (final c in g) c.toJson()],
          ],
    'deadwood': view.deadwood,
  };

  @override
  RummyView viewFromJson(Map<String, Object?> json) => RummyView(
    phase: RummyPhase.values.byName(json['phase']! as String),
    yourHand: [
      for (final c in json['yourHand']! as List)
        RummyCard.fromJson((c as Map).cast<String, Object?>()),
    ],
    wildCard: RummyCard.fromJson(
      (json['wildCard']! as Map).cast<String, Object?>(),
    ),
    wildRank: json['wildRank'] == null
        ? null
        : Rank.values.byName(json['wildRank']! as String),
    openTop: json['openTop'] == null
        ? null
        : RummyCard.fromJson((json['openTop']! as Map).cast<String, Object?>()),
    drawPileCount: json['drawPileCount']! as int,
    openPileCount: json['openPileCount']! as int,
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    hasDrawn: json['hasDrawn']! as bool,
    justTakenIndex: json['justTakenIndex'] as int?,
    handCounts: (json['handCounts']! as Map).cast<PlayerId, int>(),
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    winnerId: json['winnerId'] as PlayerId?,
    winningGroups: json['winningGroups'] == null
        ? null
        : [
            for (final g in json['winningGroups']! as List)
              [
                for (final c in g as List)
                  RummyCard.fromJson((c as Map).cast<String, Object?>()),
              ],
          ],
    deadwood: (json['deadwood'] as Map?)?.cast<PlayerId, int>(),
  );
}

/// The two piles, and the one operation that touches both.
class _Piles {
  List<RummyCard> draw;
  List<RummyCard> open;
  int reshuffles;
  final int seed;

  _Piles(this.draw, this.open, this.reshuffles, this.seed);

  RummyCard? take() {
    if (draw.isEmpty) {
      if (open.length <= 1) return null;

      final top = open.last;
      final recycled = open.sublist(0, open.length - 1)
        ..shuffle(Random(seed + 7919 * (reshuffles + 1)));
      draw = recycled;
      open = [top];
      reshuffles++;
    }
    return draw.removeLast();
  }
}
