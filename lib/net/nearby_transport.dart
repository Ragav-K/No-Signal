import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:nearby_connections/nearby_connections.dart';

import 'transport.dart';

/// The real radio: Google Nearby Connections over Bluetooth and Wi-Fi Direct.
///
/// This is the **only** file in the app that knows Nearby exists. Everything
/// above it talks to [Transport], which is what makes two facts survivable:
///
///  * `nearby_connections` is Android-only. A future iOS build needs a sibling
///    of this file (MultipeerConnectivity) and no other change.
///  * None of this can be tested without two physical phones — so all the
///    logic that *can* be tested lives above the interface, in
///    `host_session.dart`, `client_session.dart` and `roster.dart`, and is
///    exercised against `LoopbackTransport` instead.
///
/// What is genuinely hard here, and why the code looks the way it does:
///
///  * **Nearby's handshake is two-sided.** Both ends get
///    `onConnectionInitiated` and both must call `acceptConnection` before the
///    link opens. We auto-accept, because the room code is the access control
///    and a second confirmation dialog on both phones is noise.
///  * **Endpoint ids are per-connection.** A phone that reconnects is a new
///    endpoint, which is exactly why rejoin matches on player name.
///  * **Payloads are bytes.** JSON in, UTF-8 out, and the receiving side has to
///    cope with fragments of nonsense if a transfer is interrupted.
class NearbyTransport implements Transport {
  NearbyTransport({required this.serviceId});

  /// Namespaces our traffic so we don't discover unrelated apps using the same
  /// library. Must match on every device.
  final String serviceId;

  final _nearby = Nearby();
  final _messages = StreamController<TransportMessage>.broadcast();
  final _events = StreamController<TransportEvent>.broadcast();
  final Set<PeerId> _connected = {};

  /// Names seen during discovery, kept so a [PeerConnected] can report the
  /// advertisement that led to it.
  final Map<PeerId, String> _advertisedNames = {};

  bool _advertising = false;
  bool _discovering = false;

  @override
  Stream<TransportMessage> get messages => _messages.stream;

  @override
  Stream<TransportEvent> get events => _events.stream;

  @override
  Set<PeerId> get connectedPeers => Set.unmodifiable(_connected);

  // ------------------------------------------------------------------ host

  @override
  Future<void> startHosting({required String advertisedName}) async {
    if (_advertising) return;

    try {
      await _nearby.startAdvertising(
        advertisedName,
        // P2P_STAR: one advertiser, many discoverers, and clients cannot see
        // each other. The topology the spec asked for is a library constant.
        Strategy.P2P_STAR,
        serviceId: serviceId,
        onConnectionInitiated: _onConnectionInitiated,
        onConnectionResult: _onConnectionResult,
        onDisconnected: _onDisconnected,
      );
      _advertising = true;
    } catch (e) {
      _events.add(TransportFailed(_readable(e)));
    }
  }

  // ---------------------------------------------------------------- client

  @override
  Future<void> startDiscovery({required String advertisedName}) async {
    if (_discovering) return;

    try {
      await _nearby.startDiscovery(
        advertisedName,
        Strategy.P2P_STAR,
        serviceId: serviceId,
        onEndpointFound: (id, name, service) {
          _advertisedNames[id] = name;
          _events.add(PeerDiscovered(peerId: id, advertisedName: name));
        },
        onEndpointLost: (id) {
          if (id == null) return;
          _advertisedNames.remove(id);
          _events.add(PeerLost(id));
        },
      );
      _discovering = true;
    } catch (e) {
      _events.add(TransportFailed(_readable(e)));
    }
  }

  @override
  Future<void> stopDiscovery() async {
    if (!_discovering) return;
    try {
      await _nearby.stopDiscovery();
    } finally {
      _discovering = false;
    }
  }

  @override
  Future<void> requestConnection(PeerId peerId) async {
    try {
      await _nearby.requestConnection(
        _advertisedNames[peerId] ?? 'player',
        peerId,
        onConnectionInitiated: _onConnectionInitiated,
        onConnectionResult: _onConnectionResult,
        onDisconnected: _onDisconnected,
      );
    } catch (e) {
      _events.add(TransportFailed(_readable(e)));
    }
  }

  // -------------------------------------------------------------- handshake

  void _onConnectionInitiated(String id, ConnectionInfo info) {
    _advertisedNames[id] = info.endpointName;

    // Auto-accept. The room code already gated who could get this far, and
    // making both people confirm a dialog turns a ten-second join into a
    // thirty-second one.
    _nearby.acceptConnection(
      id,
      onPayLoadRecieved: _onPayloadReceived,
      onPayloadTransferUpdate: (_, _) {},
    );
  }

  void _onConnectionResult(String id, Status status) {
    switch (status) {
      case Status.CONNECTED:
        _connected.add(id);
        _events.add(
          PeerConnected(peerId: id, advertisedName: _advertisedNames[id] ?? ''),
        );
      case Status.REJECTED:
        _events.add(const TransportFailed('The other device declined'));
      case Status.ERROR:
        _events.add(
          const TransportFailed('Could not connect — try moving closer'),
        );
    }
  }

  void _onDisconnected(String id) {
    _connected.remove(id);
    _events.add(PeerDisconnected(id));
  }

  // --------------------------------------------------------------- payloads

  void _onPayloadReceived(String endpointId, Payload payload) {
    if (payload.type != PayloadType.BYTES) return;

    final bytes = payload.bytes;
    if (bytes == null) return;

    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, Object?>) return;
      _messages.add(TransportMessage(from: endpointId, payload: decoded));
    } catch (e) {
      // A truncated or corrupted payload must never take the app down. The
      // sessions above already treat unreadable messages as ignorable.
      if (kDebugMode) debugPrint('Nearby: undecodable payload — $e');
    }
  }

  @override
  Future<void> send(PeerId to, Map<String, Object?> message) async {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(message)));
    try {
      await _nearby.sendBytesPayload(to, bytes);
    } catch (e) {
      _events.add(TransportFailed(_readable(e)));
    }
  }

  @override
  Future<void> broadcast(Map<String, Object?> message) async {
    // Sequential rather than concurrent: Nearby's byte pipe is not fast, and
    // firing eight payloads at once over Bluetooth measurably increases the
    // chance of one failing.
    for (final peer in _connected.toList()) {
      await send(peer, message);
    }
  }

  @override
  Future<void> stop() async {
    try {
      if (_advertising) await _nearby.stopAdvertising();
      if (_discovering) await _nearby.stopDiscovery();
      await _nearby.stopAllEndpoints();
    } catch (_) {
      // Tearing down is best-effort. If the radio is already gone, so is the
      // problem.
    }

    _advertising = false;
    _discovering = false;
    _connected.clear();

    await _messages.close();
    await _events.close();
  }

  String _readable(Object error) {
    final text = error.toString();
    if (text.contains('MISSING_PERMISSION')) {
      return 'Missing Bluetooth or location permission';
    }
    if (text.contains('BLUETOOTH_DISABLED') || text.contains('8007')) {
      return 'Turn Bluetooth on and try again';
    }
    return 'Connection problem: $text';
  }
}
