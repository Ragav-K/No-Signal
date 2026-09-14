// PURE DART. No Flutter imports.
import 'dart:async';
import 'dart:convert';

import 'transport.dart';

/// A radio that isn't a radio.
///
/// This is the implementation promised back in Step 0, when we settled on
/// testing with a single physical phone. It satisfies [Transport] entirely in
/// memory, so the protocol, the roster, the rejoin path and — from Step 9 — a
/// complete networked game can all be driven in unit tests with no Bluetooth,
/// no permissions and no second device.
///
/// It is not a mock in the usual sense: nothing here is stubbed per-test. It's
/// a real, working transport whose medium happens to be a map. That matters,
/// because a mock only proves the code calls the methods you expected, whereas
/// this proves the two ends actually agree.
///
/// Deliberately unfaithful in one direction only: it is faster and more
/// reliable than a radio. Latency and packet loss can be simulated with
/// [latency] and [dropRate] where a test cares.
class LoopbackNetwork {
  final Map<PeerId, LoopbackTransport> _nodes = {};

  /// Artificial delay on every message. Zero by default.
  Duration latency = Duration.zero;

  /// Fraction of messages to silently discard, 0.0–1.0. For testing the
  /// resilience of anything that assumes delivery.
  double dropRate = 0;

  /// A random source for [dropRate], injected so drop patterns are repeatable.
  double Function()? nextRandom;

  /// An existing node, or null. Tests use this to reach in and yank a radio.
  LoopbackTransport? node(PeerId id) => _nodes[id];

  /// Create a node on this fake network.
  LoopbackTransport createNode(PeerId id) {
    final node = LoopbackTransport._(id, this);
    _nodes[id] = node;
    return node;
  }

  Iterable<LoopbackTransport> get _hosts =>
      _nodes.values.where((n) => n._hosting);

  void _deliver(PeerId from, PeerId to, Map<String, Object?> message) {
    final target = _nodes[to];
    if (target == null || target._stopped) return;

    if (dropRate > 0) {
      final roll = nextRandom?.call() ?? 0;
      if (roll < dropRate) return;
    }

    // Round-trip through JSON even in memory. It costs nothing and it catches
    // the class of bug where a message happens to work locally because both
    // sides shared an object reference — which would then fail only on a real
    // radio, in a hostel, at midnight.
    final encoded = jsonEncode(message);

    void send() {
      if (target._stopped) return;
      target._messages.add(
        TransportMessage(
          from: from,
          payload: jsonDecode(encoded) as Map<String, Object?>,
        ),
      );
    }

    if (latency == Duration.zero) {
      send();
    } else {
      Timer(latency, send);
    }
  }
}

/// One device on a [LoopbackNetwork].
class LoopbackTransport implements Transport {
  LoopbackTransport._(this.peerId, this._network);

  final PeerId peerId;
  final LoopbackNetwork _network;

  final _messages = StreamController<TransportMessage>.broadcast();
  final _events = StreamController<TransportEvent>.broadcast();
  final Set<PeerId> _connected = {};

  bool _hosting = false;
  bool _discovering = false;
  bool _stopped = false;
  String _advertisedName = '';

  @override
  Stream<TransportMessage> get messages => _messages.stream;

  @override
  Stream<TransportEvent> get events => _events.stream;

  @override
  Set<PeerId> get connectedPeers => Set.unmodifiable(_connected);

  @override
  Future<void> startHosting({required String advertisedName}) async {
    _hosting = true;
    _advertisedName = advertisedName;

    // Anyone already looking should see us appear, exactly as they would when
    // a real host starts advertising mid-search.
    for (final node in _network._nodes.values) {
      if (node._discovering && node != this) {
        node._events.add(
          PeerDiscovered(peerId: peerId, advertisedName: advertisedName),
        );
      }
    }
  }

  @override
  Future<void> startDiscovery({required String advertisedName}) async {
    _discovering = true;
    _advertisedName = advertisedName;

    for (final host in _network._hosts) {
      if (host == this) continue;
      _events.add(
        PeerDiscovered(
          peerId: host.peerId,
          advertisedName: host._advertisedName,
        ),
      );
    }
  }

  @override
  Future<void> stopDiscovery() async {
    _discovering = false;
  }

  @override
  Future<void> requestConnection(PeerId target) async {
    final host = _network._nodes[target];
    if (host == null || !host._hosting) {
      _events.add(const TransportFailed('That room is no longer there'));
      return;
    }

    _connected.add(target);
    host._connected.add(peerId);

    _events.add(
      PeerConnected(peerId: target, advertisedName: host._advertisedName),
    );
    host._events.add(
      PeerConnected(peerId: peerId, advertisedName: _advertisedName),
    );
  }

  @override
  Future<void> send(PeerId to, Map<String, Object?> message) async {
    if (_stopped) return;
    _network._deliver(peerId, to, message);
  }

  @override
  Future<void> broadcast(Map<String, Object?> message) async {
    for (final to in _connected) {
      await send(to, message);
    }
  }

  /// Simulate this device walking out of range.
  ///
  /// Not part of [Transport] — it's a test affordance. A real device doesn't
  /// get asked to drop; it just does.
  void simulateDrop() {
    for (final other in _connected.toList()) {
      _network._nodes[other]?._connected.remove(peerId);
      _network._nodes[other]?._events.add(PeerDisconnected(peerId));
    }
    _connected.clear();
    _hosting = false;
    _discovering = false;
  }

  @override
  Future<void> stop() async {
    simulateDrop();
    _stopped = true;
    await _messages.close();
    await _events.close();
    _network._nodes.remove(peerId);
  }
}
