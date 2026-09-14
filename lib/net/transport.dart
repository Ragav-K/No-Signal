// PURE DART. No Flutter imports, and — importantly — no plugin imports.

/// A device on the other end of a radio link.
///
/// Deliberately *not* a [PlayerId]. A peer is a phone; a player is a person.
/// They map one-to-one most of the time, but a player who drops out and rejoins
/// comes back as the same player on a **different** peer id, and the rejoin
/// logic in `roster.dart` depends on the two being distinguishable.
typedef PeerId = String;

/// Something the radio noticed.
sealed class TransportEvent {
  const TransportEvent();
}

/// A host was seen while discovering. Not connected yet.
final class PeerDiscovered extends TransportEvent {
  final PeerId peerId;

  /// What the host is advertising itself as — for us, the room code plus a
  /// display name.
  final String advertisedName;

  const PeerDiscovered({required this.peerId, required this.advertisedName});
}

/// A discovered host went out of range before we connected.
final class PeerLost extends TransportEvent {
  final PeerId peerId;
  const PeerLost(this.peerId);
}

/// A link is up and bytes can flow.
final class PeerConnected extends TransportEvent {
  final PeerId peerId;
  final String advertisedName;
  const PeerConnected({required this.peerId, required this.advertisedName});
}

/// A link went away — walked out of range, app killed, radio off.
final class PeerDisconnected extends TransportEvent {
  final PeerId peerId;
  const PeerDisconnected(this.peerId);
}

/// The radio itself failed. Not a rejected move — a broken pipe.
final class TransportFailed extends TransportEvent {
  final String reason;
  const TransportFailed(this.reason);
}

/// One JSON message that arrived from [from].
class TransportMessage {
  final PeerId from;
  final Map<String, Object?> payload;

  const TransportMessage({required this.from, required this.payload});
}

/// Architecture rule #2: how bytes travel, and nothing else.
///
/// Everything above this interface — the lobby, the roster, the game engines —
/// is written against these six methods and never learns whether the bytes went
/// over Bluetooth, Wi-Fi Direct, or a list in memory.
///
/// That containment is what makes two awkward facts survivable:
///
///  * `nearby_connections` is **Android-only**. When this app goes
///    cross-platform, one file gets a sibling. Nothing else changes.
///  * Radios need two physical devices to test. [LoopbackTransport] implements
///    this same interface in memory, so the entire protocol, roster and rejoin
///    path are unit-tested on a laptop with no phones at all.
///
/// The interface is deliberately message-passing rather than request/response.
/// Radios drop, reorder and delay; an API shaped like a function call would
/// invite code that assumes a reply is coming.
abstract interface class Transport {
  /// Become the host and start advertising under [advertisedName].
  ///
  /// For us that string carries the room code, because Nearby gives us exactly
  /// one field to broadcast and the code has to reach clients before any
  /// connection exists.
  Future<void> startHosting({required String advertisedName});

  /// Start looking for hosts. Discoveries arrive as [PeerDiscovered].
  Future<void> startDiscovery({required String advertisedName});

  /// Ask to connect to a discovered host. Success arrives as [PeerConnected].
  Future<void> requestConnection(PeerId peerId);

  /// Stop scanning, keeping any existing connections.
  ///
  /// Worth its own method rather than folding into [stop]: scanning is one of
  /// the most power-hungry things a radio does, and Nearby's own documentation
  /// warns it degrades the throughput of connections made while it runs. A
  /// client that has found its room should stop looking.
  Future<void> stopDiscovery();

  /// Send one JSON message to one peer.
  Future<void> send(PeerId to, Map<String, Object?> message);

  /// Send to every connected peer.
  ///
  /// On the host this is the fan-out half of the star. Clients never call it —
  /// see the topology note in [HostSession].
  Future<void> broadcast(Map<String, Object?> message);

  /// Messages from peers.
  Stream<TransportMessage> get messages;

  /// Connection lifecycle.
  Stream<TransportEvent> get events;

  /// Whoever is currently connected.
  Set<PeerId> get connectedPeers;

  /// Tear everything down: stop advertising, stop discovering, drop links.
  Future<void> stop();
}
