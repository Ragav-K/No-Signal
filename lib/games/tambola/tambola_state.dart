// PURE DART. No Flutter imports.
import '../../core/player.dart';
import 'tambola_ticket.dart';

/// What you can shout for.
enum TambolaPrize {
  /// Any five numbers on your ticket.
  earlyFive,
  topLine,
  middleLine,
  bottomLine,

  /// The outermost number of the top row and of the bottom row.
  corners,

  /// All fifteen. Ends the game.
  fullHouse,
}

extension TambolaPrizeInfo on TambolaPrize {
  String get label => switch (this) {
    TambolaPrize.earlyFive => 'Early five',
    TambolaPrize.topLine => 'Top line',
    TambolaPrize.middleLine => 'Middle line',
    TambolaPrize.bottomLine => 'Bottom line',
    TambolaPrize.corners => 'Four corners',
    TambolaPrize.fullHouse => 'Full house',
  };

  /// Points for winning it. The full house is the game; the rest are the
  /// reasons to keep looking at your ticket before then.
  int get points => switch (this) {
    TambolaPrize.fullHouse => 5,
    TambolaPrize.earlyFive => 1,
    TambolaPrize.corners => 2,
    _ => 2,
  };

  /// Which numbers on a ticket this prize needs.
  ///
  /// Null for [earlyFive], which is about how many rather than which.
  List<int>? requiredNumbers(Ticket ticket) => switch (this) {
    TambolaPrize.earlyFive => null,
    TambolaPrize.topLine => rowNumbers(ticket, 0),
    TambolaPrize.middleLine => rowNumbers(ticket, 1),
    TambolaPrize.bottomLine => rowNumbers(ticket, 2),
    TambolaPrize.corners => cornerNumbers(ticket),
    TambolaPrize.fullHouse => numbersOn(ticket),
  };
}

/// The complete truth about a game.
///
/// The tickets are the secret. Eight people times fifteen numbers, and only
/// your own fifteen ever leave this object — which is exactly how it works
/// with paper, where you can see that your neighbour has a ticket but not
/// what is on it.
class TambolaState {
  final List<PlayerId> playerOrder;

  /// Who is running the game. The first seat, which over the radio is the
  /// host — the person who would be holding the bag of tokens.
  final PlayerId callerId;

  final Map<PlayerId, Ticket> tickets;

  /// Numbers still to come, in the order they will be called. Shuffled once
  /// from the seed, so a game is reproducible and nobody can peek ahead.
  final List<int> bag;

  /// Numbers already called, oldest first.
  final List<int> called;

  /// What each player has crossed off. Cosmetic — a claim is checked against
  /// [called] and the ticket, never against this, so forgetting to mark a
  /// number cannot cost you a prize.
  final Map<PlayerId, Set<int>> marks;

  final Map<TambolaPrize, PlayerId> claimed;

  final int seed;

  const TambolaState({
    required this.playerOrder,
    required this.callerId,
    required this.tickets,
    required this.bag,
    required this.called,
    required this.marks,
    required this.claimed,
    required this.seed,
  });

  TambolaState copyWith({
    List<int>? bag,
    List<int>? called,
    Map<PlayerId, Set<int>>? marks,
    Map<TambolaPrize, PlayerId>? claimed,
  }) => TambolaState(
    playerOrder: playerOrder,
    callerId: callerId,
    tickets: tickets,
    bag: bag ?? this.bag,
    called: called ?? this.called,
    marks: marks ?? this.marks,
    claimed: claimed ?? this.claimed,
    seed: seed,
  );

  Ticket ticketOf(PlayerId id) => tickets[id]!;

  int? get lastCalled => called.isEmpty ? null : called.last;

  /// The game ends when somebody has the full house.
  PlayerId? get winnerId => claimed[TambolaPrize.fullHouse];

  bool get isFinished => winnerId != null || bag.isEmpty;

  /// How many of [numbers] have been called.
  int calledCount(Iterable<int> numbers) {
    final seen = called.toSet();
    return numbers.where(seen.contains).length;
  }
}

/// Everything a player can do.
sealed class TambolaMove {
  const TambolaMove();
}

/// Draw the next number out of the bag.
///
/// Only the caller may, and — as with the dice in Ludo — the move carries no
/// number. The bag decides.
final class CallNumber extends TambolaMove {
  final PlayerId callerId;
  const CallNumber(this.callerId);
}

/// Cross a number off your own ticket, or put it back.
final class ToggleMark extends TambolaMove {
  final PlayerId playerId;
  final int number;
  const ToggleMark({required this.playerId, required this.number});
}

/// Shout.
final class ClaimPrize extends TambolaMove {
  final PlayerId playerId;
  final TambolaPrize prize;
  const ClaimPrize({required this.playerId, required this.prize});
}

/// What one player is allowed to know.
///
/// Your ticket, your marks, and everything that happens out loud: the numbers
/// called and who has won what. Nobody else's fifteen numbers are in here.
class TambolaView {
  final List<PlayerId> playerOrder;
  final PlayerId callerId;
  final bool youAreCaller;

  final Ticket yourTicket;
  final Set<int> yourMarks;

  final List<int> called;
  final int? lastCalled;
  final int numbersLeft;

  final Map<TambolaPrize, PlayerId> claimed;

  /// Prizes still up for grabs, in the order they are usually shouted for.
  final List<TambolaPrize> open;

  final PlayerId? winnerId;

  const TambolaView({
    required this.playerOrder,
    required this.callerId,
    required this.youAreCaller,
    required this.yourTicket,
    required this.yourMarks,
    required this.called,
    required this.numbersLeft,
    required this.claimed,
    required this.open,
    this.lastCalled,
    this.winnerId,
  });

  /// How many of your fifteen have come up.
  int get yourCalledCount {
    final seen = called.toSet();
    return numbersOn(yourTicket).where(seen.contains).length;
  }
}
