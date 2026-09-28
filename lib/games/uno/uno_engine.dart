// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'uno_state.dart';

/// The rules of UNO.
///
/// House rules, decided once and written down here so the table is not
/// arguing about them at midnight:
///
///  * **The round opens on a number card.** Keep flipping until one turns up.
///    Opening on a draw-two means the first player is punished before they
///    have taken a turn, which is a poor way to start.
///  * **No stacking.** A draw-two cannot be answered with another draw-two.
///    Stacking is fun and it is also how one round takes forty minutes.
///  * **Draw one, not until playable.** If it is unplayable, pass. Drawing
///    until you can play empties the deck and hands the round to whoever went
///    first.
///  * **Wild draw four may be played whenever you like.** The real rule — only
///    when you hold no matching colour — needs somebody to check the liar's
///    hand, and no phone should be showing anybody else's cards to settle it.
///  * **Saying UNO is part of playing the card**, not a separate race. Anybody
///    may catch a silent player and they take two.
///
/// Every function here is pure. The engine has no idea whether a move came
/// from a tap or a Bluetooth packet, which is the whole reason the same file
/// serves the pass-and-play screen and the networked one.
class UnoEngine implements GameEngine<UnoState, UnoMove, UnoView> {
  const UnoEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 8;

  /// Cards dealt to each player.
  static const kHandSize = 7;

  /// The penalty for being caught sitting on one card in silence.
  static const kUnoPenalty = 2;

  @override
  UnoState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'UNO needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'UNO takes at most $maxPlayers players, got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final deck = buildDeck()..shuffle(rng);

    final order = setup.players.map((p) => p.id).toList();
    final hands = <PlayerId, List<UnoCard>>{for (final id in order) id: []};

    // Deal one card at a time round the table, the way you would by hand.
    for (var i = 0; i < kHandSize; i++) {
      for (final id in order) {
        hands[id]!.add(deck.removeLast());
      }
    }

    // Flip until a number turns up. Anything else goes back to the bottom.
    late UnoCard starter;
    while (true) {
      final card = deck.removeLast();
      if (card.rank.isNumber) {
        starter = card;
        break;
      }
      deck.insert(0, card);
    }

    return UnoState(
      playerOrder: order,
      hands: hands,
      drawPile: deck,
      discardPile: [starter],
      activeColour: starter.colour,
      turnIndex: 0,
      direction: 1,
      saidUno: const {},
      hasDrawn: false,
      phase: UnoPhase.playing,
      reshuffleCount: 0,
      seed: setup.seed,
    );
  }

  @override
  MoveOutcome<UnoState> applyMove(UnoState state, UnoMove move) =>
      switch (move) {
        PlayCard() => _play(state, move),
        DrawCard(:final playerId) => _draw(state, playerId),
        PassTurn(:final playerId) => _pass(state, playerId),
        CatchUno() => _catch(state, move),
      };

  // --- The four moves -------------------------------------------------

  MoveOutcome<UnoState> _play(UnoState state, PlayCard move) {
    if (state.phase != UnoPhase.playing) {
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
        '(${state.activeColour.name})',
      );
    }
    if (card.isWild &&
        (move.chosenColour == null || move.chosenColour == UnoColour.wild)) {
      return const MoveRejected('Pick a colour for the wild');
    }

    final newHand = [...hand]..removeAt(move.handIndex);
    final hands = {...state.hands, move.playerId: newHand};

    // Saying it is part of the move. Growing back past one card clears it, so
    // you have to say it again next time you get down to your last card.
    final saidUno = {...state.saidUno}..remove(move.playerId);
    if (move.callUno && newHand.length == 1) saidUno.add(move.playerId);

    final piles = _Piles(
      [...state.drawPile],
      [...state.discardPile, card],
      state.reshuffleCount,
      state.seed,
    );

    final colour = card.isWild ? move.chosenColour! : card.colour;

    if (newHand.isEmpty) {
      return MoveAccepted(
        state.copyWith(
          hands: hands,
          drawPile: piles.draw,
          discardPile: piles.discard,
          activeColour: colour,
          saidUno: saidUno,
          hasDrawn: false,
          phase: UnoPhase.finished,
          winnerId: move.playerId,
          reshuffleCount: piles.reshuffles,
        ),
      );
    }

    // Direction first: a reverse changes who "next" means, and the draw
    // penalties below have to land on the right person.
    var direction = state.direction;
    var steps = 1;

    switch (card.rank) {
      case UnoRank.skip:
        steps = 2;
      case UnoRank.reverse:
        direction = -direction;
        // With two players there is nobody to reverse past, so the card acts
        // as a skip and the player goes again.
        steps = state.playerOrder.length == 2 ? 2 : 1;
      case UnoRank.drawTwo:
      case UnoRank.wildDrawFour:
        steps = 2;
      default:
        steps = 1;
    }

    final penalty = switch (card.rank) {
      UnoRank.drawTwo => 2,
      UnoRank.wildDrawFour => 4,
      _ => 0,
    };

    if (penalty > 0) {
      final victim = _seatAfter(state, direction, 1);
      final victimHand = [...hands[victim]!];
      for (var i = 0; i < penalty; i++) {
        final drawn = piles.take();
        if (drawn == null) break;
        victimHand.add(drawn);
      }
      hands[victim] = victimHand;
      saidUno.remove(victim);
    }

    return MoveAccepted(
      state.copyWith(
        hands: hands,
        drawPile: piles.draw,
        discardPile: piles.discard,
        activeColour: colour,
        turnIndex: _seatIndexAfter(state, direction, steps),
        direction: direction,
        saidUno: saidUno,
        hasDrawn: false,
        reshuffleCount: piles.reshuffles,
      ),
    );
  }

  MoveOutcome<UnoState> _draw(UnoState state, PlayerId playerId) {
    if (state.phase != UnoPhase.playing) {
      return const MoveRejected('The round is over');
    }
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (state.hasDrawn) {
      return const MoveRejected('You have already drawn — play it or pass');
    }

    final piles = _Piles(
      [...state.drawPile],
      [...state.discardPile],
      state.reshuffleCount,
      state.seed,
    );
    final card = piles.take();
    if (card == null) {
      // Both piles empty. Vanishingly unlikely, but "the deck ran out" must
      // not be an exception thrown at the host mid-round.
      return const MoveRejected('No cards left to draw');
    }

    return MoveAccepted(
      state.copyWith(
        hands: {
          ...state.hands,
          playerId: [...state.handOf(playerId), card],
        },
        drawPile: piles.draw,
        discardPile: piles.discard,
        saidUno: {...state.saidUno}..remove(playerId),
        hasDrawn: true,
        reshuffleCount: piles.reshuffles,
      ),
    );
  }

  MoveOutcome<UnoState> _pass(UnoState state, PlayerId playerId) {
    if (state.phase != UnoPhase.playing) {
      return const MoveRejected('The round is over');
    }
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (!state.hasDrawn) {
      return const MoveRejected('Draw a card before passing');
    }

    return MoveAccepted(
      state.copyWith(
        turnIndex: _seatIndexAfter(state, state.direction, 1),
        hasDrawn: false,
      ),
    );
  }

  MoveOutcome<UnoState> _catch(UnoState state, CatchUno move) {
    if (state.phase != UnoPhase.playing) {
      return const MoveRejected('The round is over');
    }
    if (!state.playerOrder.contains(move.callerId)) {
      return const MoveRejected('No such caller');
    }
    if (!state.catchable.contains(move.targetId)) {
      return const MoveRejected('They are not sitting on a silent last card');
    }

    final piles = _Piles(
      [...state.drawPile],
      [...state.discardPile],
      state.reshuffleCount,
      state.seed,
    );
    final hand = [...state.handOf(move.targetId)];
    for (var i = 0; i < kUnoPenalty; i++) {
      final card = piles.take();
      if (card == null) break;
      hand.add(card);
    }

    // Note the turn does not move. Catching somebody is not a turn, it is a
    // heckle, and the player whose turn it is still has to play.
    return MoveAccepted(
      state.copyWith(
        hands: {...state.hands, move.targetId: hand},
        drawPile: piles.draw,
        discardPile: piles.discard,
        reshuffleCount: piles.reshuffles,
      ),
    );
  }

  // --- Turn arithmetic ------------------------------------------------

  int _seatIndexAfter(UnoState state, int direction, int steps) {
    final n = state.playerOrder.length;
    return ((state.turnIndex + direction * steps) % n + n) % n;
  }

  PlayerId _seatAfter(UnoState state, int direction, int steps) =>
      state.playerOrder[_seatIndexAfter(state, direction, steps)];

  // --- Rule #3 ---------------------------------------------------------

  @override
  UnoView viewFor(UnoState state, PlayerId viewer) {
    final finished = state.phase == UnoPhase.finished;

    return UnoView(
      phase: state.phase,
      // The one place a hand crosses this boundary, and only ever the
      // viewer's own.
      yourHand: List.unmodifiable(state.handOf(viewer)),
      playableIndices: viewer == state.currentPlayer
          ? state.playableIndicesFor(viewer)
          : const [],
      topCard: state.topCard,
      activeColour: state.activeColour,
      currentPlayer: state.currentPlayer,
      yourTurn: viewer == state.currentPlayer,
      hasDrawn: state.hasDrawn && viewer == state.currentPlayer,
      handCounts: {
        for (final id in state.playerOrder) id: state.handOf(id).length,
      },
      playerOrder: List.unmodifiable(state.playerOrder),
      direction: state.direction,
      drawPileCount: state.drawPile.length,
      catchable: state.catchable,
      saidUno: state.saidUno.toList(),
      winnerId: state.winnerId,
      handPoints: finished ? _handPoints(state) : null,
    );
  }

  Map<PlayerId, int> _handPoints(UnoState state) => {
    for (final id in state.playerOrder)
      id: state.handOf(id).fold(0, (sum, c) => sum + c.rank.points),
  };

  @override
  bool isComplete(UnoState state) => state.phase == UnoPhase.finished;

  /// The winner collects the value of everybody else's remaining cards.
  ///
  /// Which is why going out on a nine beats going out on a zero: the score is
  /// what other people are still holding, so the longer you make them hold it,
  /// the more it is worth.
  @override
  Map<PlayerId, int> roundScores(UnoState state) {
    if (state.phase != UnoPhase.finished || state.winnerId == null) {
      return {for (final id in state.playerOrder) id: 0};
    }
    final points = _handPoints(state);
    final total = points.values.fold(0, (a, b) => a + b);
    return {
      for (final id in state.playerOrder) id: id == state.winnerId ? total : 0,
    };
  }

  /// Every UNO move belongs to exactly one person.
  ///
  /// There is not a single [HostOnly] here, and that is the point: in Imposter
  /// a forged move wastes a vote, but in UNO it plays a card out of somebody
  /// else's hand. The host checks each of these against the seat the packet
  /// arrived on before the move gets anywhere near the deck.
  @override
  MoveAuthority authorityOf(UnoState state, UnoMove move) => switch (move) {
    PlayCard(:final playerId) => AuthoredBy(playerId),
    DrawCard(:final playerId) => AuthoredBy(playerId),
    PassTurn(:final playerId) => AuthoredBy(playerId),
    CatchUno(:final callerId) => AuthoredBy(callerId),
  };

  // --- Wire format ------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(UnoMove move) => switch (move) {
    PlayCard(
      :final playerId,
      :final handIndex,
      :final chosenColour,
      :final callUno,
    ) =>
      {
        'type': 'play',
        'playerId': playerId,
        'handIndex': handIndex,
        'chosenColour': chosenColour?.name,
        'callUno': callUno,
      },
    DrawCard(:final playerId) => {'type': 'draw', 'playerId': playerId},
    PassTurn(:final playerId) => {'type': 'pass', 'playerId': playerId},
    CatchUno(:final callerId, :final targetId) => {
      'type': 'catch',
      'callerId': callerId,
      'targetId': targetId,
    },
  };

  @override
  UnoMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'play' => PlayCard(
          playerId: json['playerId']! as PlayerId,
          handIndex: json['handIndex']! as int,
          chosenColour: json['chosenColour'] == null
              ? null
              : UnoColour.values.byName(json['chosenColour']! as String),
          callUno: json['callUno'] as bool? ?? false,
        ),
        'draw' => DrawCard(json['playerId']! as PlayerId),
        'pass' => PassTurn(json['playerId']! as PlayerId),
        'catch' => CatchUno(
          callerId: json['callerId']! as PlayerId,
          targetId: json['targetId']! as PlayerId,
        ),
        final unknown => throw ArgumentError('Unknown UNO move type: $unknown'),
      };

  @override
  Map<String, Object?> viewToJson(UnoView view) => {
    'phase': view.phase.name,
    'yourHand': [for (final c in view.yourHand) c.toJson()],
    'playableIndices': view.playableIndices,
    'topCard': view.topCard.toJson(),
    'activeColour': view.activeColour.name,
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'hasDrawn': view.hasDrawn,
    'handCounts': view.handCounts,
    'playerOrder': view.playerOrder,
    'direction': view.direction,
    'drawPileCount': view.drawPileCount,
    'catchable': view.catchable,
    'saidUno': view.saidUno,
    'winnerId': view.winnerId,
    'handPoints': view.handPoints,
  };

  @override
  UnoView viewFromJson(Map<String, Object?> json) => UnoView(
    phase: UnoPhase.values.byName(json['phase']! as String),
    yourHand: [
      for (final c in json['yourHand']! as List)
        UnoCard.fromJson((c as Map).cast<String, Object?>()),
    ],
    playableIndices: (json['playableIndices']! as List).cast<int>(),
    topCard: UnoCard.fromJson(
      (json['topCard']! as Map).cast<String, Object?>(),
    ),
    activeColour: UnoColour.values.byName(json['activeColour']! as String),
    currentPlayer: json['currentPlayer']! as PlayerId,
    yourTurn: json['yourTurn']! as bool,
    hasDrawn: json['hasDrawn']! as bool,
    handCounts: (json['handCounts']! as Map).cast<PlayerId, int>(),
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    direction: json['direction']! as int,
    drawPileCount: json['drawPileCount']! as int,
    catchable: (json['catchable']! as List).cast<PlayerId>(),
    saidUno: (json['saidUno']! as List).cast<PlayerId>(),
    winnerId: json['winnerId'] as PlayerId?,
    handPoints: (json['handPoints'] as Map?)?.cast<PlayerId, int>(),
  );
}

/// The draw and discard piles, and the one operation that touches both.
///
/// A mutable scratch object used inside a single [UnoEngine.applyMove] call
/// and thrown away. The engine stays pure — nothing here escapes except the
/// two new lists that go into the next [UnoState].
class _Piles {
  List<UnoCard> draw;
  List<UnoCard> discard;
  int reshuffles;
  final int seed;

  _Piles(this.draw, this.discard, this.reshuffles, this.seed);

  /// One card off the top, recycling the discard pile if the draw pile has run
  /// out. Null only if there is genuinely nothing left anywhere.
  UnoCard? take() {
    if (draw.isEmpty) {
      if (discard.length <= 1) return null;

      // The card in play stays on the table; everything under it is turned
      // over and shuffled. Seeded off the round's own seed plus a counter, so
      // it is reproducible without being the same shuffle every time.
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
