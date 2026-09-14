// PURE DART. No Flutter imports.
import '../core/player.dart';

/// Everything that crosses the radio, as JSON.
///
/// One sealed family with a `type` tag, so the receiving switch is exhaustive
/// and an unknown message is a loud error rather than a silent no-op.
///
/// Design rules baked in here:
///
///  * **Clients send moves, never state.** A client cannot tell the host what
///    the world looks like — only what it would like to do. Everything else
///    flows host → client.
///  * **Views, not states.** The host ships each client its own filtered
///    [GameEngine.viewFor] output. The full state never leaves the host, which
///    is architecture rule #3 extended across the wire.
///  * **Every message is small.** Nearby's byte payloads are capped and a
///    32 KB message is a bad idea over Bluetooth anyway.
sealed class NetMessage {
  const NetMessage();

  Map<String, Object?> toJson();

  static NetMessage fromJson(Map<String, Object?> json) =>
      switch (json['type'] as String?) {
        'hello' => ClientHello.fromJson(json),
        'welcome' => Welcome.fromJson(json),
        'rejected' => JoinRejected.fromJson(json),
        'lobby' => LobbyUpdate.fromJson(json),
        'gameStarted' => GameStarted.fromJson(json),
        'move' => MoveRequest.fromJson(json),
        'view' => ViewUpdate.fromJson(json),
        'moveRejected' => MoveRejectedNotice.fromJson(json),
        'hostLeft' => const HostLeft(),
        'ping' => const Ping(),
        final unknown => throw ArgumentError('Unknown message type: $unknown'),
      };
}

// ------------------------------------------------------------ client → host

/// First thing a client says. The name is how rejoin works.
final class ClientHello extends NetMessage {
  final String playerName;

  /// Bumped whenever the wire format changes incompatibly. A host running an
  /// older build should say so rather than behave strangely — over Bluetooth
  /// in a hostel there is no app store to blame.
  final int protocolVersion;

  const ClientHello({
    required this.playerName,
    this.protocolVersion = kProtocolVersion,
  });

  @override
  Map<String, Object?> toJson() => {
    'type': 'hello',
    'playerName': playerName,
    'protocolVersion': protocolVersion,
  };

  factory ClientHello.fromJson(Map<String, Object?> json) => ClientHello(
    playerName: json['playerName']! as String,
    protocolVersion: json['protocolVersion'] as int? ?? 0,
  );
}

/// A client wants to make a move. The host decides whether it happens.
final class MoveRequest extends NetMessage {
  final String gameId;

  /// The game's own move JSON, straight from `engine.moveToJson`. The transport
  /// layer never inspects it — it doesn't know what a move is.
  final Map<String, Object?> move;

  const MoveRequest({required this.gameId, required this.move});

  @override
  Map<String, Object?> toJson() => {
    'type': 'move',
    'gameId': gameId,
    'move': move,
  };

  factory MoveRequest.fromJson(Map<String, Object?> json) => MoveRequest(
    gameId: json['gameId']! as String,
    move: (json['move']! as Map).cast<String, Object?>(),
  );
}

// ------------------------------------------------------------ host → client

/// You're in. Here's who you are.
final class Welcome extends NetMessage {
  final PlayerId yourPlayerId;
  final String roomCode;
  final bool wasRejoin;

  const Welcome({
    required this.yourPlayerId,
    required this.roomCode,
    required this.wasRejoin,
  });

  @override
  Map<String, Object?> toJson() => {
    'type': 'welcome',
    'yourPlayerId': yourPlayerId,
    'roomCode': roomCode,
    'wasRejoin': wasRejoin,
  };

  factory Welcome.fromJson(Map<String, Object?> json) => Welcome(
    yourPlayerId: json['yourPlayerId']! as PlayerId,
    roomCode: json['roomCode']! as String,
    wasRejoin: json['wasRejoin']! as bool,
  );
}

/// You're not in, and here is a sentence you can read out to the room.
final class JoinRejected extends NetMessage {
  final String reason;
  const JoinRejected(this.reason);

  @override
  Map<String, Object?> toJson() => {'type': 'rejected', 'reason': reason};

  factory JoinRejected.fromJson(Map<String, Object?> json) =>
      JoinRejected(json['reason']! as String);
}

/// One seat in the room, as clients see it.
class LobbySeat {
  final PlayerId playerId;
  final String name;
  final bool isHost;
  final bool connected;

  const LobbySeat({
    required this.playerId,
    required this.name,
    required this.isHost,
    required this.connected,
  });

  Map<String, Object?> toJson() => {
    'playerId': playerId,
    'name': name,
    'isHost': isHost,
    'connected': connected,
  };

  factory LobbySeat.fromJson(Map<String, Object?> json) => LobbySeat(
    playerId: json['playerId']! as PlayerId,
    name: json['name']! as String,
    isHost: json['isHost']! as bool,
    connected: json['connected']! as bool,
  );
}

/// The room, every time it changes.
final class LobbyUpdate extends NetMessage {
  final String roomCode;
  final List<LobbySeat> seats;

  const LobbyUpdate({required this.roomCode, required this.seats});

  @override
  Map<String, Object?> toJson() => {
    'type': 'lobby',
    'roomCode': roomCode,
    'seats': seats.map((s) => s.toJson()).toList(),
  };

  factory LobbyUpdate.fromJson(Map<String, Object?> json) => LobbyUpdate(
    roomCode: json['roomCode']! as String,
    seats: (json['seats']! as List)
        .map((e) => LobbySeat.fromJson((e as Map).cast<String, Object?>()))
        .toList(),
  );
}

/// The host has dealt. Clients switch to the game screen.
///
/// The seed travels so every device can reproduce anything deterministic
/// locally — but the host still owns the authoritative state. The seed is for
/// display and debugging, not for clients to simulate ahead.
final class GameStarted extends NetMessage {
  final String gameId;
  final int seed;
  final List<LobbySeat> seats;

  const GameStarted({
    required this.gameId,
    required this.seed,
    required this.seats,
  });

  @override
  Map<String, Object?> toJson() => {
    'type': 'gameStarted',
    'gameId': gameId,
    'seed': seed,
    'seats': seats.map((s) => s.toJson()).toList(),
  };

  factory GameStarted.fromJson(Map<String, Object?> json) => GameStarted(
    gameId: json['gameId']! as String,
    seed: json['seed']! as int,
    seats: (json['seats']! as List)
        .map((e) => LobbySeat.fromJson((e as Map).cast<String, Object?>()))
        .toList(),
  );
}

/// One player's filtered view of the round.
///
/// Sent individually, never broadcast — the whole point is that each client
/// receives a *different* payload. Broadcasting this type would undo rule #3
/// in one line, which is why [HostSession] routes it per-peer.
final class ViewUpdate extends NetMessage {
  final String gameId;
  final Map<String, Object?> view;

  const ViewUpdate({required this.gameId, required this.view});

  @override
  Map<String, Object?> toJson() => {
    'type': 'view',
    'gameId': gameId,
    'view': view,
  };

  factory ViewUpdate.fromJson(Map<String, Object?> json) => ViewUpdate(
    gameId: json['gameId']! as String,
    view: (json['view']! as Map).cast<String, Object?>(),
  );
}

/// Your move didn't happen, and why.
final class MoveRejectedNotice extends NetMessage {
  final String reason;
  const MoveRejectedNotice(this.reason);

  @override
  Map<String, Object?> toJson() => {'type': 'moveRejected', 'reason': reason};

  factory MoveRejectedNotice.fromJson(Map<String, Object?> json) =>
      MoveRejectedNotice(json['reason']! as String);
}

/// The host is gone. There is no migration — see [HostSession].
final class HostLeft extends NetMessage {
  const HostLeft();

  @override
  Map<String, Object?> toJson() => {'type': 'hostLeft'};
}

/// Keeps the link warm and lets each side notice silence.
final class Ping extends NetMessage {
  const Ping();

  @override
  Map<String, Object?> toJson() => {'type': 'ping'};
}

/// Wire format version. Bump on any incompatible change.
const kProtocolVersion = 1;
