import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/net/client_session.dart';
import 'package:no_signal/net/host_session.dart';
import 'package:no_signal/net/loopback_transport.dart';
import 'package:no_signal/net/protocol.dart';
import 'package:no_signal/net/roster.dart';

/// End-to-end transport tests, run entirely in memory.
///
/// This is the payoff from architecture rule #2. Every one of these drives a
/// real [HostSession] talking to real [ClientSession]s over a real
/// implementation of [Transport] — the medium just happens to be a map instead
/// of a Bluetooth radio. Nothing is stubbed, so when Step 9 swaps in
/// `NearbyTransport` the logic above it is already proven.
void main() {
  late LoopbackNetwork net;
  late FakeClock clock;

  setUp(() {
    net = LoopbackNetwork();
    clock = FakeClock();
  });

  /// Let queued microtasks and stream events settle.
  Future<void> settle() => Future<void>.delayed(Duration.zero);

  HostSession makeHost({String code = 'K7NP', int maxPlayers = 8}) =>
      HostSession(
        net.createNode('host'),
        hostName: 'Ragav',
        maxPlayers: maxPlayers,
        roomCode: code,
        clock: clock.call,
      );

  ClientSession makeClient(String peerId, String name) =>
      ClientSession(net.createNode(peerId), playerName: name);

  /// Search, connect, say hello, settle.
  Future<void> joinRoom(ClientSession client) async {
    await client.startSearching();
    await settle();
    await client.joinByCode('K7NP');
    await settle();
    await settle();
  }

  group('discovery and joining', () {
    test('a client discovers a host and reads the code off the ad', () async {
      final host = makeHost();
      await host.start();

      final client = makeClient('c1', 'Priya');
      await client.startSearching();
      await settle();

      expect(client.rooms, hasLength(1));
      expect(client.rooms.single.roomCode, 'K7NP');
      expect(client.rooms.single.hostName, 'Ragav');
    });

    test('a host that starts advertising later is still discovered', () async {
      // The realistic order: someone opens Join before the host opens Host.
      final client = makeClient('c1', 'Priya');
      await client.startSearching();
      await settle();
      expect(client.rooms, isEmpty);

      final host = makeHost();
      await host.start();
      await settle();

      expect(client.rooms, hasLength(1));
    });

    test(
      'joining by code seats the player and tells them who they are',
      () async {
        final host = makeHost();
        await host.start();

        final client = makeClient('c1', 'Priya');
        await joinRoom(client);

        expect(client.status, ClientStatus.inLobby);
        expect(client.myPlayerId, isNotNull);
        expect(client.roomCode, 'K7NP');
        expect(host.seats.map((s) => s.name), ['Ragav', 'Priya']);
      },
    );

    test('joining by a code nobody is advertising simply fails', () async {
      final host = makeHost(code: 'K7NP');
      await host.start();

      final client = makeClient('c1', 'Priya');
      await client.startSearching();
      await settle();

      expect(await client.joinByCode('QQQQ'), isFalse);
      expect(client.status, ClientStatus.searching);
    });

    test('the discovered list is the fallback for a mistyped code', () async {
      final host = makeHost();
      await host.start();

      final client = makeClient('c1', 'Priya');
      await client.startSearching();
      await settle();

      // Didn't type anything — just tapped the room in the list.
      await client.joinRoom(client.rooms.single.peerId);
      await settle();
      await settle();

      expect(client.status, ClientStatus.inLobby);
    });

    test('a duplicate name is rejected with a readable reason', () async {
      final host = makeHost();
      await host.start();

      final first = makeClient('c1', 'Priya');
      await joinRoom(first);

      final second = makeClient('c2', 'priya');
      await joinRoom(second);

      expect(second.status, ClientStatus.rejected);
      expect(second.lastError, contains('already using that name'));
      expect(host.seats, hasLength(2));
    });

    test('a full room turns people away', () async {
      final host = makeHost(maxPlayers: 2);
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);

      final b = makeClient('c2', 'Arun');
      await joinRoom(b);

      expect(b.status, ClientStatus.rejected);
      expect(b.lastError, contains('full'));
    });

    test('a mismatched protocol version is refused, and says so', () async {
      final host = makeHost();
      await host.start();

      // Hand-rolled hello from a hypothetical older build.
      final rogue = net.createNode('old');
      await rogue.startDiscovery(advertisedName: 'Old');
      await rogue.requestConnection('host');
      await settle();

      final received = <Map<String, Object?>>[];
      rogue.messages.listen((m) => received.add(m.payload));

      await rogue.send('host', {
        'type': 'hello',
        'playerName': 'Ancient',
        'protocolVersion': 0,
      });
      await settle();

      expect(received.any((m) => m['type'] == 'rejected'), isTrue);
      expect(host.seats, hasLength(1), reason: 'not seated');
    });
  });

  group('the lobby', () {
    test('everyone sees everyone, including the host', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      final b = makeClient('c2', 'Arun');

      LobbyUpdate? lastForA;
      a.lobbyChanges.listen((u) => lastForA = u);

      await joinRoom(a);
      await joinRoom(b);
      await settle();

      expect(lastForA, isNotNull);
      expect(lastForA!.seats.map((s) => s.name), ['Ragav', 'Priya', 'Arun']);
      expect(
        lastForA!.seats.firstWhere((s) => s.name == 'Ragav').isHost,
        isTrue,
      );
    });

    test('a dropout shows as disconnected, not missing', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      final b = makeClient('c2', 'Arun');
      await joinRoom(a);
      await joinRoom(b);

      LobbyUpdate? lastForB;
      b.lobbyChanges.listen((u) => lastForB = u);

      _dropClient(net, 'c1');
      await settle();

      final priya = lastForB!.seats.firstWhere((s) => s.name == 'Priya');
      expect(priya.connected, isFalse);
      expect(lastForB!.seats, hasLength(3), reason: 'seat is held');
    });
  });

  group('rejoining over the wire', () {
    test('a returning player gets their original seat back', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);
      final originalId = a.myPlayerId;

      _dropClient(net, 'c1');
      await settle();
      clock.advance(20000);

      final back = makeClient('c1-again', 'Priya');
      final notices = <String>[];
      back.notices.listen(notices.add);
      await joinRoom(back);

      expect(back.status, ClientStatus.inLobby);
      expect(back.myPlayerId, originalId, reason: 'same seat, same identity');
      expect(notices, contains('Welcome back — your seat was held'));
      expect(host.seats, hasLength(2), reason: 'no duplicate seat');
    });

    test('after the grace period they come back as somebody new', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);
      final originalId = a.myPlayerId;

      _dropClient(net, 'c1');
      await settle();
      clock.advance(HostRoster.kRejoinGraceMillis + 1);

      final back = makeClient('c1-again', 'Priya');
      await joinRoom(back);

      expect(back.status, ClientStatus.inLobby);
      expect(back.myPlayerId, isNot(originalId));
      expect(host.seats, hasLength(2));
    });
  });

  group('starting a game', () {
    test('clients are told, and switch state', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);

      GameStarted? started;
      a.gameStarts.listen((g) => started = g);

      host.announceGameStart(gameId: 'imposter', seed: 4242);
      await settle();

      expect(started, isNotNull);
      expect(started!.gameId, 'imposter');
      expect(started!.seed, 4242);
      expect(started!.seats.map((s) => s.name), ['Ragav', 'Priya']);
      expect(a.status, ClientStatus.inGame);
    });
  });

  group('views are per-player (architecture rule #3 across the wire)', () {
    test('each client receives only its own view', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      final b = makeClient('c2', 'Arun');
      await joinRoom(a);
      await joinRoom(b);

      final aViews = <Map<String, Object?>>[];
      final bViews = <Map<String, Object?>>[];
      a.viewUpdates.listen((v) => aViews.add(v.view));
      b.viewUpdates.listen((v) => bViews.add(v.view));

      final priyaId = host.seats.firstWhere((s) => s.name == 'Priya').playerId;
      final arunId = host.seats.firstWhere((s) => s.name == 'Arun').playerId;

      host.sendView(
        toPlayer: priyaId,
        gameId: 'imposter',
        view: {'yourWord': 'Dog'},
      );
      host.sendView(
        toPlayer: arunId,
        gameId: 'imposter',
        view: {'yourWord': 'Cat'},
      );
      await settle();

      expect(aViews.single['yourWord'], 'Dog');
      expect(bViews.single['yourWord'], 'Cat');
      // The decisive assertion: Priya never saw Arun's word.
      expect(aViews.any((v) => v['yourWord'] == 'Cat'), isFalse);
    });

    test('the host view never goes near the radio', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);

      final aViews = <Map<String, Object?>>[];
      a.viewUpdates.listen((v) => aViews.add(v.view));

      host.sendView(
        toPlayer: host.hostPlayerId,
        gameId: 'imposter',
        view: {'yourWord': 'HOST SECRET'},
      );
      await settle();

      expect(aViews, isEmpty);
    });

    test('a view for a disconnected player is simply not sent', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);
      final priyaId = a.myPlayerId!;

      _dropClient(net, 'c1');
      await settle();

      // Must not throw, must not queue anything at a dead peer.
      host.sendView(
        toPlayer: priyaId,
        gameId: 'imposter',
        view: {'yourWord': 'Dog'},
      );
      await settle();
    });
  });

  group('moves flow client to host only', () {
    test('a move arrives tagged with who sent it', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);

      final received = <HostedMove>[];
      host.moveRequests.listen(received.add);

      await a.sendMove(gameId: 'imposter', move: {'type': 'markRevealed'});
      await settle();

      expect(received, hasLength(1));
      expect(received.single.fromPlayerId, a.myPlayerId);
      expect(received.single.gameId, 'imposter');
      expect(received.single.move['type'], 'markRevealed');
    });

    test('a move from a peer with no seat is refused', () async {
      final host = makeHost();
      await host.start();

      final rogue = net.createNode('rogue');
      await rogue.startDiscovery(advertisedName: 'Rogue');
      await rogue.requestConnection('host');
      await settle();

      final replies = <Map<String, Object?>>[];
      rogue.messages.listen((m) => replies.add(m.payload));

      final moves = <HostedMove>[];
      host.moveRequests.listen(moves.add);

      // Never said hello, so never got a seat.
      await rogue.send('host', {
        'type': 'move',
        'gameId': 'imposter',
        'move': {'type': 'markRevealed'},
      });
      await settle();

      expect(moves, isEmpty);
      expect(replies.any((m) => m['type'] == 'moveRejected'), isTrue);
    });

    test('a rejected move comes back as a readable notice', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);

      final notices = <String>[];
      a.notices.listen(notices.add);

      host.rejectMove(toPeer: 'c1', reason: 'You have already voted');
      await settle();

      expect(notices, contains('You have already voted'));
    });

    test('garbage does not take the host down', () async {
      final host = makeHost();
      await host.start();

      final rogue = net.createNode('rogue');
      await rogue.startDiscovery(advertisedName: 'Rogue');
      await rogue.requestConnection('host');
      await settle();

      await rogue.send('host', {'type': 'utter-nonsense'});
      await rogue.send('host', {'no-type-at-all': true});
      await settle();

      // Still alive and still serving.
      final a = makeClient('c1', 'Priya');
      await joinRoom(a);
      expect(a.status, ClientStatus.inLobby);
    });
  });

  group('the host leaving', () {
    test('clients are told plainly, not left guessing', () async {
      final host = makeHost();
      await host.start();

      final a = makeClient('c1', 'Priya');
      await joinRoom(a);

      await host.stop();
      await settle();

      // The distinction that matters: hostGone, not a generic failure.
      expect(a.status, ClientStatus.hostGone);
    });

    test(
      'a plain dropout is reported differently from a deliberate exit',
      () async {
        final host = makeHost();
        await host.start();

        final a = makeClient('c1', 'Priya');
        await joinRoom(a);

        _dropHost(net);
        await settle();

        expect(a.status, ClientStatus.failed);
        expect(a.lastError, contains('Lost the connection'));
      },
    );
  });

  test('messages survive a real JSON round trip', () async {
    // The loopback encodes and decodes every message, so a payload that only
    // worked because both sides shared an object would fail here rather than
    // on a phone at midnight.
    final host = makeHost();
    await host.start();

    final a = makeClient('c1', 'Priya');
    await joinRoom(a);

    final views = <Map<String, Object?>>[];
    a.viewUpdates.listen((v) => views.add(v.view));

    host.sendView(
      toPlayer: a.myPlayerId!,
      gameId: 'imposter',
      view: {
        'nested': {
          'list': [1, 2, 3],
          'null': null,
          'bool': true,
        },
      },
    );
    await settle();

    expect(views.single['nested'], {
      'list': [1, 2, 3],
      'null': null,
      'bool': true,
    });
  });
}

/// Yank a client's radio, as if they walked out of range.
void _dropClient(LoopbackNetwork net, String peerId) {
  net.node(peerId)!.simulateDrop();
}

/// Yank the host's radio without the courtesy of a HostLeft.
void _dropHost(LoopbackNetwork net) {
  net.node('host')!.simulateDrop();
}

class FakeClock {
  int millis = 1000000;
  int call() => millis;
  void advance(int by) => millis += by;
}
