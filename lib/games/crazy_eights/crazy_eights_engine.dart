// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'crazy_eights_state.dart';

/// The rules of Crazy Eights.
///
/// House rules, decided once and written down here:
///
///  * **Hand size is 5, except heads-up.** Two players get 7 each, the
///    standard adjustment for a two-handed round so the game doesn't end in a
///    handful of turns. Three or more players get 5 each.
///  * **The round opens on whatever is flipped, eights included.** Unlike
///    UNO's "reflip until a number" rule, an opening eight is not a problem
///    here: nobody *played* it, so there is nobody to make a suit
///    declaration. Its own printed suit simply governs play until somebody
///    later plays an eight of their own.
///  * **Draw until you can play, then you must.** [DrawCard] is one atomic
///    move that pulls cards off the stock until the player holds a legal
///    play or the stock (and the discard pile recycled beneath it) is
///    genuinely empty. There is no separate "pass" move: if the deck is
///    exhausted and nothing playable turned up, the turn moves on by itself
///    as part of the same move. This mirrors UNO's draw-until-empty
///    recycling but skips UNO's separate `hasDrawn` / `PassTurn` pair, since
///    "keep drawing until you can go" doesn't need a second player decision
///    the way UNO's "draw one, then choose" does.
///  * **No stacking, no skips, no reverses.** Play always proceeds in seating
///    order. Eights are the only special card.
///
/// Every function here is pure, exactly like [UnoEngine] — no Flutter, no
/// storage, no idea whether a move came from a tap or a packet.
class CrazyEightsEngine
    implements GameEngine<CrazyEightsState, CrazyEightsMove, CrazyEightsView> {
  const CrazyEightsEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 6;

  /// Cards dealt to each player when there are more than two of them.
  static const kHandSize = 5;

  /// Cards dealt to each player in a two-player round.
  static const kHandSizeTwoPlayer = 7;

  @override
  CrazyEightsState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Crazy Eights needs at least $minPlayers players, '
        'got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Crazy Eights takes at most $maxPlayers players, '
        'got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final deck = buildDeck()..shuffle(rng);

    final order = setup.players.map((p) => p.id).toList();
    final hands = <PlayerId, List<PlayingCard>>{for (final id in order) id: []};

    final handSize = order.length == 2 ? kHandSizeTwoPlayer : kHandSize;

    // Deal one card at a time round the table, the way you would by hand.
    for (var i = 0; i < handSize; i++) {
      for (final id in order) {
        hands[id]!.add(deck.removeLast());
      }
    }

    final starter = deck.removeLast();

    return CrazyEightsState(
      playerOrder: order,
      hands: hands,
      drawPile: deck,
      discardPile: [starter],
      effectiveSuit: starter.suit,
      turnIndex: 0,
      hasDrawn: false,
      phase: CrazyEightsPhase.playing,
      reshuffleCount: 0,
      seed: setup.seed,
    );
  }

  @override
  MoveOutcome<CrazyEightsState> applyMove(
    CrazyEightsState state,
    CrazyEightsMove move,
  ) => switch (move) {
    PlayCard() => _play(state, move),
    DrawCard(:final playerId) => _draw(state, playerId),
  };

  // --- The two moves ----------------------------------------------------

  MoveOutcome<CrazyEightsState> _play(CrazyEightsState state, PlayCard move) {
    if (state.phase != CrazyEightsPhase.playing) {
      return const MoveRejected('The round is over');
    }
    if (move.playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }

    final hand = state.handOf(move.playerId);
    if (move.handIndex < 0 || move.handIndex >= hand.length) {
      return MoveRejected('No card at position ${move.handIndex}');
    }

    final card = hand[move.handIndex];
    if (!state.canPlay(card)) {
      return MoveRejected(
        '$card does not go on ${state.topCard} '
        '(${state.effectiveSuit.label})',
      );
    }
    if (card.isEight && move.declaredSuit == null) {
      return const MoveRejected('Pick a suit for the eight');
    }

    final newHand = [...hand]..removeAt(move.handIndex);
    final hands = {...state.hands, move.playerId: newHand};

    final discardPile = [...state.discardPile, card];
    final suit = card.isEight ? move.declaredSuit! : card.suit;

    if (newHand.isEmpty) {
      return MoveAccepted(
        state.copyWith(
          hands: hands,
          discardPile: discardPile,
          effectiveSuit: suit,
          hasDrawn: false,
          phase: CrazyEightsPhase.finished,
          winnerId: move.playerId,
        ),
      );
    }

    return MoveAccepted(
      state.copyWith(
        hands: hands,
        discardPile: discardPile,
        effectiveSuit: suit,
        turnIndex: state.seatIndexAfter(1),
        hasDrawn: false,
      ),
    );
  }

  MoveOutcome<CrazyEightsState> _draw(
    CrazyEightsState state,
    PlayerId playerId,
  ) {
    if (state.phase != CrazyEightsPhase.playing) {
      return const MoveRejected('The round is over');
    }
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (state.hasDrawn) {
      return const MoveRejected('You have already drawn a playable card');
    }
    if (state.hasPlayableCard(playerId)) {
      return const MoveRejected('You already have a legal play');
    }

    final piles = _Piles(
      [...state.drawPile],
      [...state.discardPile],
      state.reshuffleCount,
      state.seed,
    );

    var hand = [...state.handOf(playerId)];
    var drewSomething = false;

    // Keep drawing until a legal play appears in the hand, or there is
    // genuinely nothing left to draw.
    while (!_canPlayAny(state, hand)) {
      final card = piles.take();
      if (card == null) break;
      hand.add(card);
      drewSomething = true;
    }

    final hands = {...state.hands, playerId: hand};
    final stillNothing = !_canPlayAny(state, hand);

    if (stillNothing) {
      // The stock (and the discard pile beneath it) is exhausted and this
      // player still has no legal play. Per the documented house rule, the
      // turn simply passes rather than leaving the round stuck.
      return MoveAccepted(
        state.copyWith(
          hands: hands,
          drawPile: piles.draw,
          discardPile: piles.discard,
          turnIndex: state.seatIndexAfter(1),
          hasDrawn: false,
          reshuffleCount: piles.reshuffles,
        ),
      );
    }

    if (!drewSomething) {
      // Should not happen — a caller only sends DrawCard when there is
      // nothing playable yet — but keep the engine honest either way.
      return const MoveRejected('Nothing to draw');
    }

    return MoveAccepted(
      state.copyWith(
        hands: hands,
        drawPile: piles.draw,
        discardPile: piles.discard,
        hasDrawn: true,
        reshuffleCount: piles.reshuffles,
      ),
    );
  }

  bool _canPlayAny(CrazyEightsState state, List<PlayingCard> hand) =>
      hand.any(state.canPlay);

  // --- Rule #3 ------------------------------------------------------------

  @override
  CrazyEightsView viewFor(CrazyEightsState state, PlayerId viewer) {
    final finished = state.phase == CrazyEightsPhase.finished;

    return CrazyEightsView(
      phase: state.phase,
      // The one place a hand crosses this boundary, and only ever the
      // viewer's own.
      yourHand: List.unmodifiable(state.handOf(viewer)),
      playableIndices: viewer == state.currentPlayer
          ? state.playableIndicesFor(viewer)
          : const [],
      topCard: state.topCard,
      effectiveSuit: state.effectiveSuit,
      currentPlayer: state.currentPlayer,
      yourTurn: viewer == state.currentPlayer,
      hasDrawn: state.hasDrawn && viewer == state.currentPlayer,
      handCounts: {
        for (final id in state.playerOrder) id: state.handOf(id).length,
      },
      playerOrder: List.unmodifiable(state.playerOrder),
      drawPileCount: state.drawPile.length,
      winnerId: state.winnerId,
      handPoints: finished ? _handPoints(state) : null,
    );
  }

  Map<PlayerId, int> _handPoints(CrazyEightsState state) => {
    for (final id in state.playerOrder)
      id: state.handOf(id).fold(0, (sum, c) => sum + c.rank.points),
  };

  @override
  bool isComplete(CrazyEightsState state) =>
      state.phase == CrazyEightsPhase.finished;

  /// The winner collects the point value of everybody else's remaining
  /// hand — the same "winner takes what others failed to shed" shape as
  /// [UnoEngine.roundScores]. Going out while an opponent still holds an
  /// eight is worth the most, since eights are the costliest card to be
  /// caught with.
  @override
  Map<PlayerId, int> roundScores(CrazyEightsState state) {
    if (state.phase != CrazyEightsPhase.finished || state.winnerId == null) {
      return {for (final id in state.playerOrder) id: 0};
    }
    final points = _handPoints(state);
    final total = points.values.fold(0, (a, b) => a + b);
    return {
      for (final id in state.playerOrder) id: id == state.winnerId ? total : 0,
    };
  }

  /// Every Crazy Eights move belongs to exactly one person, the same as
  /// UNO's. The host checks each of these against the seat the packet
  /// arrived on before the move gets anywhere near the deck.
  @override
  MoveAuthority authorityOf(CrazyEightsState state, CrazyEightsMove move) =>
      switch (move) {
        PlayCard(:final playerId) => AuthoredBy(playerId),
        DrawCard(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format ---------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(CrazyEightsMove move) => switch (move) {
    PlayCard(:final playerId, :final handIndex, :final declaredSuit) => {
      'type': 'play',
      'playerId': playerId,
      'handIndex': handIndex,
      'declaredSuit': declaredSuit?.name,
    },
    DrawCard(:final playerId) => {'type': 'draw', 'playerId': playerId},
  };

  @override
  CrazyEightsMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'play' => PlayCard(
          playerId: json['playerId']! as PlayerId,
          handIndex: json['handIndex']! as int,
          declaredSuit: json['declaredSuit'] == null
              ? null
              : CardSuit.values.byName(json['declaredSuit']! as String),
        ),
        'draw' => DrawCard(json['playerId']! as PlayerId),
        final unknown =>
          throw ArgumentError('Unknown Crazy Eights move type: $unknown'),
      };

  @override
  Map<String, Object?> viewToJson(CrazyEightsView view) => {
    'phase': view.phase.name,
    'yourHand': [for (final c in view.yourHand) c.toJson()],
    'playableIndices': view.playableIndices,
    'topCard': view.topCard.toJson(),
    'effectiveSuit': view.effectiveSuit.name,
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'hasDrawn': view.hasDrawn,
    'handCounts': view.handCounts,
    'playerOrder': view.playerOrder,
    'drawPileCount': view.drawPileCount,
    'winnerId': view.winnerId,
    'handPoints': view.handPoints,
  };

  @override
  CrazyEightsView viewFromJson(Map<String, Object?> json) => CrazyEightsView(
    phase: CrazyEightsPhase.values.byName(json['phase']! as String),
    yourHand: [
      for (final c in json['yourHand']! as List)
        PlayingCard.fromJson((c as Map).cast<String, Object?>()),
    ],
    playableIndices: (json['playableIndices']! as List).cast<int>(),
    topCard: PlayingCard.fromJson((json['topCard']! as Map).cast<String, Object?>()),
    effectiveSuit: CardSuit.values.byName(json['effectiveSuit']! as String),
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    hasDrawn: json['hasDrawn']! as bool,
    handCounts: (json['handCounts']! as Map).cast<PlayerId, int>(),
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    drawPileCount: json['drawPileCount']! as int,
    winnerId: json['winnerId'] as PlayerId?,
    handPoints: (json['handPoints'] as Map?)?.cast<PlayerId, int>(),
  );
}

/// The stock and discard piles, and the one operation that touches both.
///
/// A mutable scratch object used inside a single [CrazyEightsEngine._draw]
/// call and thrown away, exactly like UNO's `_Piles`. Nothing here escapes
/// except the two new lists that go into the next [CrazyEightsState].
class _Piles {
  List<PlayingCard> draw;
  List<PlayingCard> discard;
  int reshuffles;
  final int seed;

  _Piles(this.draw, this.discard, this.reshuffles, this.seed);

  /// One card off the top of the stock, recycling the discard pile (every
  /// card but the one in play) if the stock has run out. Null only if there
  /// is genuinely nothing left anywhere.
  PlayingCard? take() {
    if (draw.isEmpty) {
      if (discard.length <= 1) return null;

      final top = discard.last;
      final recycled = discard.sublist(0, discard.length - 1)
        ..shuffle(Random(seed + 7919 * (reshuffles + 1)));
      draw = recycled;
      discard = [top];
      reshuffles++;
    }
    return draw.removeLast();
  }
}
