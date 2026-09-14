// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'blackjack_state.dart';

/// The rules of Blackjack, party variant.
///
/// **No money, no chips, no stakes.** This is a party-game collection, not a
/// casino, and a real-money (or even pretend-money) betting loop has no place
/// here. Instead the round pays out in the same currency every other game in
/// this app uses: [roundScores] points, added to the running scoreboard by
/// [SessionController]. Beat the dealer and you get a point; beat it with a
/// natural blackjack and you get two; push, lose, or bust and you get
/// nothing. Nobody ever goes negative — bragging rights only.
///
/// **The dealer is not a person.** A human dealer role would mean somebody
/// sits out, or the phone changes hands mid-round in a way none of this app's
/// other face-up games do. Simpler and more standard: a rules-based dealer
/// that always hits on 16 or below and stands on 17 or above, exactly as a
/// real casino's house rules require. It needs no move of its own — see
/// below.
///
/// ## The deck
///
/// Same technique as [LudoEngine]'s dice, applied to a shuffle: a fresh
/// 52-card deck is built and Fisher–Yates shuffled using a `Random` seeded
/// from `setup.seed` alone, once, in [createInitialState]. From there the
/// deck lives in [BlackjackState.deck] and every draw — a player's hit, or a
/// card dealt to the dealer — just pops the next card off the front. No
/// engine method ever touches a fresh `Random()`; replaying the same seed
/// against the same sequence of moves always deals the same cards in the
/// same order. Two to six players can never get close to exhausting one
/// 52-card deck in a round, so there is no reshuffle to design for.
///
/// ## The dealer's whole turn happens inside one move
///
/// A human dealer plays across several visible decisions; this one does not
/// need to, because there is nobody at the table for it to perform for.
/// [applyMove] resolves [Stand] and a busting [Hit] by checking whether the
/// player who just finished was the *last* one still playing — if so, the
/// dealer's hole card is flipped and the dealer draws (deterministically, off
/// the same seeded deck) until it reaches 17, all inside that single
/// `applyMove` call, and every player's [RoundOutcome] is computed in the
/// same step. The alternative — a separate `DealerPlay` move, or a
/// half-finished state waiting for somebody to advance the dealer — would
/// invent a decision that does not exist: the dealer is not a player and
/// nobody is choosing whether it hits. Folding it into the triggering move
/// keeps `applyMove` the single place state changes, exactly per
/// architecture rule #4, and keeps a client from ever seeing a stuck state
/// with nothing legal to do.
class BlackjackEngine
    implements GameEngine<BlackjackState, BlackjackMove, BlackjackView> {
  const BlackjackEngine();

  @override
  int get minPlayers => 2;

  @override
  int? get maxPlayers => 6;

  /// A dealer hits below this total, and stands at or above it. Standard
  /// casino house rules.
  static const kDealerStandsAt = 17;

  @override
  BlackjackState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Blackjack needs at least $minPlayers players, got '
        '${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Blackjack takes at most $maxPlayers players, got '
        '${setup.playerCount}',
      );
    }

    final order = setup.players.map((p) => p.id).toList();

    final deck = buildDeck();
    deck.shuffle(Random(setup.seed));

    var i = 0;
    PlayingCard draw() => deck[i++];

    // Two cards each, dealt round-robin like a real table, then the dealer.
    final hands = {for (final id in order) id: <PlayingCard>[]};
    for (var round = 0; round < 2; round++) {
      for (final id in order) {
        hands[id]!.add(draw());
      }
    }
    final dealerHand = [draw(), draw()];

    return BlackjackState(
      playerOrder: order,
      deck: deck.sublist(i),
      hands: hands,
      statuses: {for (final id in order) id: HandStatus.playing},
      turnIndex: 0,
      dealerHand: dealerHand,
      dealerRevealed: false,
      outcomes: const {},
      seed: setup.seed,
    );
  }

  @override
  MoveOutcome<BlackjackState> applyMove(
    BlackjackState state,
    BlackjackMove move,
  ) => switch (move) {
    Hit(:final playerId) => _hit(state, playerId),
    Stand(:final playerId) => _stand(state, playerId),
  };

  // --- Playing -------------------------------------------------------------

  MoveOutcome<BlackjackState> _hit(BlackjackState state, PlayerId playerId) {
    final rejected = _rejectIfNotPlaying(state, playerId);
    if (rejected != null) return rejected;

    final deck = [...state.deck];
    final card = deck.removeAt(0);
    final hand = [...state.handOf(playerId), card];
    final hands = {...state.hands, playerId: hand};

    final value = handValue(hand);
    if (value.isBust) {
      final statuses = {...state.statuses, playerId: HandStatus.busted};
      return MoveAccepted(
        _advanceOrResolveDealer(
          state.copyWith(deck: deck, hands: hands, statuses: statuses),
        ),
      );
    }

    // 21 exactly plays like standing — nothing more a hit could do for you —
    // but that's the player's call in casino rules only when they choose to
    // stand; here we simply leave them able to hit again if they dare (up to
    // busting), matching normal Blackjack where 21 does not auto-stand
    // unless it's a natural two-card blackjack, which can't happen after a
    // hit anyway.
    return MoveAccepted(state.copyWith(deck: deck, hands: hands));
  }

  MoveOutcome<BlackjackState> _stand(
    BlackjackState state,
    PlayerId playerId,
  ) {
    final rejected = _rejectIfNotPlaying(state, playerId);
    if (rejected != null) return rejected;

    final statuses = {...state.statuses, playerId: HandStatus.stood};
    return MoveAccepted(
      _advanceOrResolveDealer(state.copyWith(statuses: statuses)),
    );
  }

  MoveOutcome<BlackjackState>? _rejectIfNotPlaying(
    BlackjackState state,
    PlayerId playerId,
  ) {
    if (state.isFinished) return const MoveRejected('The round is over');
    if (playerId != state.currentPlayer) {
      return const MoveRejected('Not your turn');
    }
    if (state.statusOf(playerId) != HandStatus.playing) {
      return MoveRejected(
        state.statusOf(playerId) == HandStatus.busted
            ? 'You already busted'
            : 'You already stood',
      );
    }
    return null;
  }

  /// Move to the next player still waiting their turn, or — if that was the
  /// last one — play out and resolve the dealer's whole turn right here. See
  /// the class doc for why this happens inside a single [applyMove] call.
  BlackjackState _advanceOrResolveDealer(BlackjackState state) {
    var next = state.turnIndex + 1;
    while (next < state.playerOrder.length &&
        state.statusOf(state.playerOrder[next]) != HandStatus.playing) {
      next++;
    }

    if (next < state.playerOrder.length) {
      return state.copyWith(turnIndex: next);
    }

    return _playDealer(state.copyWith(turnIndex: next));
  }

  BlackjackState _playDealer(BlackjackState state) {
    var deck = [...state.deck];
    var dealerHand = [...state.dealerHand];

    // Only worth drawing at all if somebody is still in the running — a
    // table that busted out entirely still gets the courtesy of a revealed
    // hole card, but the dealer does not draw pointlessly against nobody.
    final anyoneLeft = state.playerOrder.any(
      (id) => state.statusOf(id) != HandStatus.busted,
    );

    if (anyoneLeft) {
      var value = handValue(dealerHand);
      while (value.total < kDealerStandsAt) {
        dealerHand = [...dealerHand, deck.removeAt(0)];
        value = handValue(dealerHand);
      }
    }

    final dealerFinal = handValue(dealerHand);
    final outcomes = <PlayerId, RoundOutcome>{
      for (final id in state.playerOrder)
        id: _resolve(state, id, dealerFinal),
    };

    return state.copyWith(
      deck: deck,
      dealerHand: dealerHand,
      dealerRevealed: true,
      outcomes: outcomes,
    );
  }

  RoundOutcome _resolve(
    BlackjackState state,
    PlayerId id,
    HandValue dealerFinal,
  ) {
    if (state.statusOf(id) == HandStatus.busted) return RoundOutcome.bust;

    final mine = handValue(state.handOf(id));

    if (dealerFinal.isBust) {
      return mine.isBlackjack ? RoundOutcome.blackjackWin : RoundOutcome.win;
    }

    if (mine.total > dealerFinal.total) {
      return mine.isBlackjack ? RoundOutcome.blackjackWin : RoundOutcome.win;
    }
    if (mine.total == dealerFinal.total) {
      // A natural blackjack still beats a dealer who merely reaches the same
      // total with more cards.
      if (mine.isBlackjack && !dealerFinal.isBlackjack) {
        return RoundOutcome.blackjackWin;
      }
      return RoundOutcome.push;
    }
    return RoundOutcome.lose;
  }

  // --- Rule #3 ---------------------------------------------------------

  @override
  BlackjackView viewFor(BlackjackState state, PlayerId viewer) =>
      BlackjackView(
        playerOrder: List.unmodifiable(state.playerOrder),
        hands: {
          for (final id in state.playerOrder)
            id: List.unmodifiable(state.handOf(id)),
        },
        handValues: {
          for (final id in state.playerOrder) id: state.valueOf(id),
        },
        statuses: Map.unmodifiable(state.statuses),
        currentPlayer: state.currentPlayer,
        yourTurn: viewer == state.currentPlayer,
        dealerUpCard: state.dealerHand.first,
        dealerFullHand: state.dealerRevealed
            ? List.unmodifiable(state.dealerHand)
            : null,
        dealerFinalValue: state.dealerRevealed ? state.dealerValue : null,
        dealerRevealed: state.dealerRevealed,
        outcomes: Map.unmodifiable(state.outcomes),
      );

  @override
  bool isComplete(BlackjackState state) => state.isFinished;

  /// No-stakes scoring: beat the dealer for a point, beat it with a natural
  /// blackjack for two, and everything else — push, loss, or bust — is
  /// worth nothing. Never negative; this is bragging rights, not a ledger.
  @override
  Map<PlayerId, int> roundScores(BlackjackState state) {
    if (!state.isFinished) {
      return {for (final id in state.playerOrder) id: 0};
    }
    return {
      for (final id in state.playerOrder)
        id: switch (state.outcomes[id]) {
          RoundOutcome.blackjackWin => 2,
          RoundOutcome.win => 1,
          _ => 0,
        },
    };
  }

  /// Both moves belong to whoever is named in them. The dealer never
  /// receives a move at all, so there is nothing to authorise on its behalf.
  @override
  MoveAuthority authorityOf(BlackjackState state, BlackjackMove move) =>
      switch (move) {
        Hit(:final playerId) => AuthoredBy(playerId),
        Stand(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format -----------------------------------------------------

  @override
  Map<String, Object?> moveToJson(BlackjackMove move) => switch (move) {
    Hit(:final playerId) => {'type': 'hit', 'playerId': playerId},
    Stand(:final playerId) => {'type': 'stand', 'playerId': playerId},
  };

  @override
  BlackjackMove moveFromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'hit' => Hit(json['playerId']! as PlayerId),
        'stand' => Stand(json['playerId']! as PlayerId),
        final unknown =>
          throw ArgumentError('Unknown Blackjack move type: $unknown'),
      };

  @override
  Map<String, Object?> viewToJson(BlackjackView view) => {
    'playerOrder': view.playerOrder,
    'hands': {
      for (final e in view.hands.entries)
        e.key: [for (final c in e.value) c.toJson()],
    },
    'statuses': {for (final e in view.statuses.entries) e.key: e.value.name},
    'currentPlayer': view.currentPlayer,
    'yourTurn': view.yourTurn,
    'dealerUpCard': view.dealerUpCard.toJson(),
    'dealerFullHand': view.dealerFullHand
        ?.map((c) => c.toJson())
        .toList(),
    'dealerRevealed': view.dealerRevealed,
    'outcomes': {for (final e in view.outcomes.entries) e.key: e.value.name},
  };

  @override
  BlackjackView viewFromJson(Map<String, Object?> json) {
    final hands = {
      for (final e in (json['hands']! as Map).entries)
        e.key as PlayerId: [
          for (final c in e.value as List) PlayingCard.fromJson(c as Map<String, Object?>),
        ],
    };
    final dealerFullHandJson = json['dealerFullHand'] as List?;
    final dealerFullHand = dealerFullHandJson
        ?.map((c) => PlayingCard.fromJson(c as Map<String, Object?>))
        .toList();

    return BlackjackView(
      playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
      hands: hands,
      handValues: {
        for (final e in hands.entries) e.key: handValue(e.value),
      },
      statuses: {
        for (final e in (json['statuses']! as Map).entries)
          e.key as PlayerId: HandStatus.values.byName(e.value as String),
      },
      currentPlayer: json['currentPlayer'] as PlayerId?,
      yourTurn: json['yourTurn']! as bool,
      dealerUpCard: PlayingCard.fromJson(
        json['dealerUpCard']! as Map<String, Object?>,
      ),
      dealerFullHand: dealerFullHand,
      dealerFinalValue: dealerFullHand == null
          ? null
          : handValue(dealerFullHand),
      dealerRevealed: json['dealerRevealed']! as bool,
      outcomes: {
        for (final e in (json['outcomes']! as Map).entries)
          e.key as PlayerId: RoundOutcome.values.byName(e.value as String),
      },
    );
  }
}
