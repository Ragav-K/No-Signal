import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/net/roster.dart';

/// A clock the test drives by hand, so grace periods can be exercised without
/// anybody waiting sixty real seconds.
class FakeClock {
  int millis = 1000000;
  int call() => millis;
  void advance(int by) => millis += by;
}

void main() {
  late FakeClock clock;

  HostRoster makeRoster({int maxPlayers = 8}) =>
      HostRoster(hostName: 'Ragav', maxPlayers: maxPlayers, clock: clock.call);

  setUp(() => clock = FakeClock());

  group('the host is a player (architecture rule #4)', () {
    test('the host occupies a seat from the start', () {
      final roster = makeRoster();

      expect(roster.seats, hasLength(1));
      expect(roster.hostSeat.name, 'Ragav');
      expect(roster.hostSeat.isHost, isTrue);
      expect(roster.hostSeat.connected, isTrue);
    });

    test('the host appears in the player list handed to an engine', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');

      expect(roster.toPlayers().map((p) => p.name), ['Ragav', 'Priya']);
    });

    test('the host cannot be kicked', () {
      final roster = makeRoster();
      expect(roster.removeSeat(roster.hostSeat.playerId), isFalse);
      expect(roster.seats, hasLength(1));
    });

    test('the host seat is never pruned', () {
      final roster = makeRoster();
      clock.advance(HostRoster.kRejoinGraceMillis * 10);
      expect(roster.pruneExpiredHolds(), isEmpty);
      expect(roster.seats, hasLength(1));
    });
  });

  group('joining', () {
    test('a new name gets a new seat', () {
      final roster = makeRoster();
      final outcome = roster.join(peerId: 'a', rawName: 'Priya');

      expect(outcome, isA<JoinedNewSeat>());
      expect(roster.seats, hasLength(2));
      expect(roster.seatForPeer('a')!.name, 'Priya');
    });

    test('names are trimmed', () {
      final roster = makeRoster();
      roster.join(peerId: 'a', rawName: '  Priya  ');
      expect(roster.seatForPeer('a')!.name, 'Priya');
    });

    test('blank and absurd names are refused', () {
      final roster = makeRoster();

      expect(roster.join(peerId: 'a', rawName: ''), isA<JoinDenied>());
      expect(roster.join(peerId: 'a', rawName: '   '), isA<JoinDenied>());
      expect(roster.join(peerId: 'a', rawName: 'x' * 21), isA<JoinDenied>());
      expect(roster.seats, hasLength(1));
    });

    test('a name already sitting in the room is refused', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');

      final outcome = roster.join(peerId: 'b', rawName: 'priya');

      // Two Sams have to sort it out between themselves. Silently renaming one
      // would be worse than saying no.
      expect(outcome, isA<JoinDenied>());
      expect(roster.seats, hasLength(2));
    });

    test('the host name is protected the same way', () {
      final roster = makeRoster();
      expect(roster.join(peerId: 'a', rawName: 'Ragav'), isA<JoinDenied>());
    });

    test('the same peer cannot take two seats', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
      expect(roster.join(peerId: 'a', rawName: 'Arun'), isA<JoinDenied>());
    });

    test('a full room says so, with the number in it', () {
      final roster = makeRoster(maxPlayers: 3);
      roster.join(peerId: 'a', rawName: 'Priya');
      roster.join(peerId: 'b', rawName: 'Arun');

      final outcome = roster.join(peerId: 'c', rawName: 'Sam');
      expect(outcome, isA<JoinDenied>());
      expect((outcome as JoinDenied).reason, contains('3'));
    });
  });

  group('dropping out', () {
    test('a disconnect holds the seat rather than removing it', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');

      roster.markDisconnected('a');

      expect(roster.seats, hasLength(2), reason: 'seat is held, not deleted');
      expect(roster.connectedSeats, hasLength(1));
      expect(roster.heldSeats.single.name, 'Priya');
      expect(roster.seatForPeer('a'), isNull);
    });

    test('disconnecting an unknown peer is harmless', () {
      final roster = makeRoster();
      expect(roster.markDisconnected('nobody'), isNull);
    });

    test('the hold counts down', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
      final id = roster.seats.last.playerId;

      expect(roster.holdRemainingMillis(id), isNull, reason: 'still connected');

      roster.markDisconnected('a');
      expect(roster.holdRemainingMillis(id), HostRoster.kRejoinGraceMillis);

      clock.advance(20000);
      expect(
        roster.holdRemainingMillis(id),
        HostRoster.kRejoinGraceMillis - 20000,
      );

      clock.advance(HostRoster.kRejoinGraceMillis);
      expect(roster.holdRemainingMillis(id), 0, reason: 'never negative');
    });
  });

  group('rejoining', () {
    test('the same name within the grace period gets the seat back', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
      final original = roster.seats.last.playerId;

      roster.markDisconnected('a');
      clock.advance(30000);

      // Nearby hands out a brand-new endpoint id on reconnect, which is exactly
      // why rejoin matches on name and not on peer.
      final outcome = roster.join(peerId: 'a-reconnected', rawName: 'Priya');

      expect(outcome, isA<Rejoined>());
      expect((outcome as Rejoined).seat.playerId, original);
      expect(roster.seats, hasLength(2));
      expect(roster.seatForPeer('a-reconnected')!.playerId, original);
    });

    test('rejoin is case-insensitive, because people retype casually', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
      roster.markDisconnected('a');

      expect(roster.join(peerId: 'b', rawName: 'PRIYA'), isA<Rejoined>());
    });

    test('the reclaimed seat keeps the same player id', () {
      // Critical: an engine mid-round holds this id. A new id would make the
      // returning player a stranger to the game they were already in.
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
      final before = roster.seats.last.playerId;

      roster.markDisconnected('a');
      roster.join(peerId: 'b', rawName: 'Priya');

      expect(roster.seats.last.playerId, before);
    });

    test('one second too late and the seat is gone', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
      roster.markDisconnected('a');

      clock.advance(HostRoster.kRejoinGraceMillis);

      final outcome = roster.join(peerId: 'b', rawName: 'Priya');
      expect(outcome, isA<JoinedNewSeat>());
      expect(
        roster.seats,
        hasLength(2),
        reason: 'the expired seat was pruned, not doubled up',
      );
    });

    test('an expired hold does not block a fresh join of the same name', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
      roster.markDisconnected('a');
      clock.advance(HostRoster.kRejoinGraceMillis + 1);

      // The join path prunes before matching, so the stale seat can't shadow
      // the new one.
      expect(roster.join(peerId: 'b', rawName: 'Priya'), isA<JoinedNewSeat>());
    });
  });

  group('pruning', () {
    test('removes only expired holds, and reports them', () {
      final roster = makeRoster();
      roster.join(peerId: 'a', rawName: 'Priya');
      roster.join(peerId: 'b', rawName: 'Arun');

      roster.markDisconnected('a');
      clock.advance(HostRoster.kRejoinGraceMillis + 1);
      roster.markDisconnected('b');

      final dropped = roster.pruneExpiredHolds();

      expect(dropped.map((s) => s.name), ['Priya']);
      expect(roster.seats.map((s) => s.name), ['Ragav', 'Arun']);
    });

    test('connected seats are never pruned', () {
      final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
      clock.advance(HostRoster.kRejoinGraceMillis * 5);

      expect(roster.pruneExpiredHolds(), isEmpty);
      expect(roster.seats, hasLength(2));
    });
  });

  test('kicking removes a seat for good', () {
    final roster = makeRoster()..join(peerId: 'a', rawName: 'Priya');
    final id = roster.seats.last.playerId;

    expect(roster.removeSeat(id), isTrue);
    expect(roster.seats, hasLength(1));
    expect(roster.removeSeat(id), isFalse, reason: 'already gone');
  });
}
