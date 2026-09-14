// PURE DART. No Flutter imports.
import 'dart:math';

import '../../core/game_engine.dart';
import '../../core/game_setup.dart';
import '../../core/player.dart';
import 'tambola_state.dart';
import 'tambola_ticket.dart';

/// The rules of tambola — housie, bingo, whatever it is called at your house.
///
/// House rules:
///
///  * **One ticket each.** Real games sell you six; one is plenty on a phone.
///  * **Six prizes**, each claimed once: early five, the three lines, four
///    corners and the full house.
///  * **A wrong claim is refused, not punished.** The real game bars you from
///    that prize for shouting early. Here it tells you how close you were and
///    lets you carry on — same decision as a bad rummy declaration.
///  * **Marking is for your own benefit.** A claim is checked against the
///    numbers actually called, so forgetting to cross one off never costs you
///    a prize. The marks are a convenience, not a record.
///  * **The full house ends it.** Any prizes still open are simply not won.
///
/// This is the game in the pack that most wants a phone each, and the one that
/// makes the per-player view earn its keep: nine tickets and only ever your
/// own fifteen numbers on the wire.
class TambolaEngine
    implements GameEngine<TambolaState, TambolaMove, TambolaView> {
  const TambolaEngine();

  @override
  int get minPlayers => 2;

  /// Ninety numbers goes round a lot of people. Twelve is where a phone stops
  /// being able to show the roster.
  @override
  int? get maxPlayers => 12;

  @override
  TambolaState createInitialState(GameSetup setup) {
    if (setup.playerCount < minPlayers) {
      throw ArgumentError(
        'Tambola needs at least $minPlayers players, got ${setup.playerCount}',
      );
    }
    if (setup.playerCount > maxPlayers!) {
      throw ArgumentError(
        'Tambola takes at most $maxPlayers players, got ${setup.playerCount}',
      );
    }

    final rng = Random(setup.seed);
    final order = setup.players.map((p) => p.id).toList();

    // A ticket each, and no two the same. Two identical tickets in one room
    // means two people claiming the same prize on the same number, which is
    // an argument nobody needs.
    final tickets = <PlayerId, Ticket>{};
    final seen = <String>{};
    for (final id in order) {
      Ticket ticket;
      var guard = 0;
      do {
        ticket = buildTicket(rng);
        guard++;
      } while (!seen.add(numbersOn(ticket).join(',')) && guard < 50);
      tickets[id] = ticket;
    }

    return TambolaState(
      playerOrder: order,
      // The first seat holds the bag. Over the radio that is the host.
      callerId: order.first,
      tickets: tickets,
      bag: [for (var n = 1; n <= kMaxNumber; n++) n]..shuffle(rng),
      called: const [],
      marks: {for (final id in order) id: <int>{}},
      claimed: const {},
      seed: setup.seed,
    );
  }

  @override
  MoveOutcome<TambolaState> applyMove(TambolaState state, TambolaMove move) =>
      switch (move) {
        CallNumber() => _call(state, move),
        ToggleMark() => _mark(state, move),
        ClaimPrize() => _claim(state, move),
      };

  // --- Calling -----------------------------------------------------------

  MoveOutcome<TambolaState> _call(TambolaState state, CallNumber move) {
    if (state.winnerId != null) return const MoveRejected('The game is over');
    if (move.callerId != state.callerId) {
      return const MoveRejected('Only the caller can draw a number');
    }
    if (state.bag.isEmpty) {
      return const MoveRejected('Every number has been called');
    }

    final bag = [...state.bag];
    final number = bag.removeLast();

    return MoveAccepted(
      state.copyWith(bag: bag, called: [...state.called, number]),
    );
  }

  // --- Marking -----------------------------------------------------------

  MoveOutcome<TambolaState> _mark(TambolaState state, ToggleMark move) {
    if (state.winnerId != null) return const MoveRejected('The game is over');

    final ticket = state.tickets[move.playerId];
    if (ticket == null) return const MoveRejected('You are not playing');

    if (!numbersOn(ticket).contains(move.number)) {
      return MoveRejected('${move.number} is not on your ticket');
    }
    // Marking a number nobody has called is how you lose track of the game.
    if (!state.called.contains(move.number)) {
      return MoveRejected('${move.number} has not been called yet');
    }

    final mine = {...state.marks[move.playerId] ?? <int>{}};
    mine.contains(move.number)
        ? mine.remove(move.number)
        : mine.add(move.number);

    return MoveAccepted(
      state.copyWith(marks: {...state.marks, move.playerId: mine}),
    );
  }

  // --- Claiming ----------------------------------------------------------

  MoveOutcome<TambolaState> _claim(TambolaState state, ClaimPrize move) {
    if (state.winnerId != null) return const MoveRejected('The game is over');

    final ticket = state.tickets[move.playerId];
    if (ticket == null) return const MoveRejected('You are not playing');

    if (state.claimed.containsKey(move.prize)) {
      return MoveRejected('${move.prize.label} has already gone');
    }

    // Checked against the numbers actually called, never against the marks.
    // Somebody who was talking and missed one still gets their prize.
    final needed = move.prize.requiredNumbers(ticket);

    if (needed == null) {
      // Early five: any five of yours.
      final got = state.calledCount(numbersOn(ticket));
      if (got < 5) {
        return MoveRejected('Only $got of your numbers have been called');
      }
    } else {
      final got = state.calledCount(needed);
      if (got < needed.length) {
        return MoveRejected(
          'Only $got of those ${needed.length} have been called',
        );
      }
    }

    return MoveAccepted(
      state.copyWith(claimed: {...state.claimed, move.prize: move.playerId}),
    );
  }

  // --- Rule #3 -----------------------------------------------------------

  @override
  TambolaView viewFor(TambolaState state, PlayerId viewer) => TambolaView(
    playerOrder: List.unmodifiable(state.playerOrder),
    callerId: state.callerId,
    youAreCaller: viewer == state.callerId,
    // The one thing that matters. Your fifteen numbers, and nobody else's.
    yourTicket: state.ticketOf(viewer),
    yourMarks: {...state.marks[viewer] ?? const <int>{}},
    called: List.unmodifiable(state.called),
    lastCalled: state.lastCalled,
    numbersLeft: state.bag.length,
    claimed: Map.unmodifiable(state.claimed),
    open: [
      for (final prize in TambolaPrize.values)
        if (!state.claimed.containsKey(prize)) prize,
    ],
    winnerId: state.winnerId,
  );

  @override
  bool isComplete(TambolaState state) => state.isFinished;

  /// Every prize is worth points to whoever took it.
  ///
  /// Unlike the other games there is no single winner collecting everything —
  /// tambola spreads its rewards around all evening, which is exactly why it
  /// keeps a big room interested.
  @override
  Map<PlayerId, int> roundScores(TambolaState state) {
    final scores = {for (final id in state.playerOrder) id: 0};
    state.claimed.forEach((prize, id) {
      scores[id] = (scores[id] ?? 0) + prize.points;
    });
    return scores;
  }

  /// Who may send what.
  ///
  /// [CallNumber] is the interesting one: the authority comes from the
  /// *state's* caller, not from the name inside the move. A client that sends
  /// `CallNumber(callerId: themselves)` is compared against the real caller
  /// and refused — otherwise anybody could empty the bag.
  @override
  MoveAuthority authorityOf(TambolaState state, TambolaMove move) =>
      switch (move) {
        CallNumber() => AuthoredBy(state.callerId),
        ToggleMark(:final playerId) => AuthoredBy(playerId),
        ClaimPrize(:final playerId) => AuthoredBy(playerId),
      };

  // --- Wire format --------------------------------------------------------

  @override
  Map<String, Object?> moveToJson(TambolaMove move) => switch (move) {
    CallNumber(:final callerId) => {'type': 'call', 'callerId': callerId},
    ToggleMark(:final playerId, :final number) => {
      'type': 'mark',
      'playerId': playerId,
      'number': number,
    },
    ClaimPrize(:final playerId, :final prize) => {
      'type': 'claim',
      'playerId': playerId,
      'prize': prize.name,
    },
  };

  @override
  TambolaMove moveFromJson(Map<String, Object?> json) => switch (json['type']
      as String?) {
    'call' => CallNumber(json['callerId']! as PlayerId),
    'mark' => ToggleMark(
      playerId: json['playerId']! as PlayerId,
      number: json['number']! as int,
    ),
    'claim' => ClaimPrize(
      playerId: json['playerId']! as PlayerId,
      prize: TambolaPrize.values.byName(json['prize']! as String),
    ),
    final unknown => throw ArgumentError('Unknown Tambola move type: $unknown'),
  };

  @override
  Map<String, Object?> viewToJson(TambolaView view) => {
    'playerOrder': view.playerOrder,
    'callerId': view.callerId,
    'youAreCaller': view.youAreCaller,
    'yourTicket': view.yourTicket,
    'yourMarks': view.yourMarks.toList(),
    'called': view.called,
    'lastCalled': view.lastCalled,
    'numbersLeft': view.numbersLeft,
    'claimed': {for (final e in view.claimed.entries) e.key.name: e.value},
    'open': [for (final p in view.open) p.name],
    'winnerId': view.winnerId,
  };

  @override
  TambolaView viewFromJson(Map<String, Object?> json) => TambolaView(
    playerOrder: (json['playerOrder']! as List).cast<PlayerId>(),
    callerId: json['callerId']! as PlayerId,
    youAreCaller: json['youAreCaller']! as bool,
    yourTicket: [
      for (final row in json['yourTicket']! as List) (row as List).cast<int?>(),
    ],
    yourMarks: (json['yourMarks']! as List).cast<int>().toSet(),
    called: (json['called']! as List).cast<int>(),
    lastCalled: json['lastCalled'] as int?,
    numbersLeft: json['numbersLeft']! as int,
    claimed: {
      for (final e in (json['claimed']! as Map).entries)
        TambolaPrize.values.byName(e.key as String): e.value as PlayerId,
    },
    open: [
      for (final name in json['open']! as List)
        TambolaPrize.values.byName(name as String),
    ],
    winnerId: json['winnerId'] as PlayerId?,
  );
}
