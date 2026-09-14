// PURE DART. No Flutter imports.
import 'dart:async';

import '../core/player.dart';
import 'protocol.dart';
import 'room_code.dart';
import 'transport.dart';

/// Why a client is not currently playing.
enum ClientStatus {
  idle,
  searching,
  connecting,
  waitingForWelcome,
  inLobby,
  inGame,
  rejected,
  hostGone,
  failed,
}

/// A host we can see but haven't joined.
class DiscoveredRoom {
  final PeerId peerId;
  final String roomCode;
  final String hostName;

  const DiscoveredRoom({
    required this.peerId,
    required this.roomCode,
    required this.hostName,
  });
}

/// The client half of a room.
///
/// Holds no authoritative state at all. It has a view, a lobby list, and the
/// ability to *ask* for a move. Everything it believes came from the host.
class ClientSession {
  /// Transport is positional for the same reason as [HostSession]'s.
  ClientSession(this._transport, {required this.playerName});

  final Transport _transport;
  final String playerName;

  final _statusChanges = StreamController<ClientStatus>.broadcast();
  final _lobbyChanges = StreamController<LobbyUpdate>.broadcast();
  final _roomsChanges = StreamController<List<DiscoveredRoom>>.broadcast();
  final _gameStarts = StreamController<GameStarted>.broadcast();
  final _viewUpdates = StreamController<ViewUpdate>.broadcast();
  final _notices = StreamController<String>.broadcast();

  StreamSubscription<TransportMessage>? _messageSub;
  StreamSubscription<TransportEvent>? _eventSub;

  final Map<PeerId, DiscoveredRoom> _rooms = {};

  ClientStatus _status = ClientStatus.idle;
  PeerId? _hostPeer;
  PlayerId? _myPlayerId;
  String? _roomCode;
  String? _lastError;

  ClientStatus get status => _status;
  Stream<ClientStatus> get statusChanges => _statusChanges.stream;

  /// Hosts seen so far — the fallback for when somebody mistypes the code.
  List<DiscoveredRoom> get rooms => _rooms.values.toList();
  Stream<List<DiscoveredRoom>> get roomsChanges => _roomsChanges.stream;

  Stream<LobbyUpdate> get lobbyChanges => _lobbyChanges.stream;
  Stream<GameStarted> get gameStarts => _gameStarts.stream;
  Stream<ViewUpdate> get viewUpdates => _viewUpdates.stream;

  /// Human-readable things worth showing: rejections, bounced moves.
  Stream<String> get notices => _notices.stream;

  PlayerId? get myPlayerId => _myPlayerId;
  String? get roomCode => _roomCode;
  String? get lastError => _lastError;

  /// Start looking for rooms. Discovery genuinely takes 10–20 seconds.
  Future<void> startSearching() async {
    _messageSub ??= _transport.messages.listen(_onMessage);
    _eventSub ??= _transport.events.listen(_onEvent);

    _setStatus(ClientStatus.searching);
    await _transport.startDiscovery(advertisedName: playerName);
  }

  /// Join the room advertising [code], if we've seen it.
  ///
  /// Returns false when no such room has been discovered yet — which is the
  /// common case in the first ten seconds, and why the UI keeps searching
  /// rather than declaring failure.
  Future<bool> joinByCode(String code) async {
    final wanted = RoomCode.normalise(code);
    for (final room in _rooms.values) {
      if (room.roomCode == wanted) {
        await joinRoom(room.peerId);
        return true;
      }
    }
    return false;
  }

  Future<void> joinRoom(PeerId peerId) async {
    _hostPeer = peerId;
    _setStatus(ClientStatus.connecting);
    await _transport.requestConnection(peerId);
  }

  /// Ask the host to apply a move. It may say no.
  Future<void> sendMove({
    required String gameId,
    required Map<String, Object?> move,
  }) async {
    final host = _hostPeer;
    if (host == null) return;
    await _transport.send(
      host,
      MoveRequest(gameId: gameId, move: move).toJson(),
    );
  }

  void _onEvent(TransportEvent event) {
    switch (event) {
      case PeerDiscovered(:final peerId, :final advertisedName):
        final parsed = _parseAdvertisement(peerId, advertisedName);
        if (parsed != null) {
          _rooms[peerId] = parsed;
          _roomsChanges.add(rooms);
        }

      case PeerLost(:final peerId):
        if (_rooms.remove(peerId) != null) _roomsChanges.add(rooms);

      case PeerConnected(:final peerId):
        if (peerId != _hostPeer) return;
        _setStatus(ClientStatus.waitingForWelcome);
        _transport.send(peerId, ClientHello(playerName: playerName).toJson());

      case PeerDisconnected(:final peerId):
        if (peerId != _hostPeer) return;
        // Could be the host quitting or just a dropout. If a HostLeft already
        // arrived, that status wins — it's the more informative one.
        if (_status != ClientStatus.hostGone) {
          _lastError = 'Lost the connection to the host';
          _setStatus(ClientStatus.failed);
        }

      case TransportFailed(:final reason):
        _lastError = reason;
        _setStatus(ClientStatus.failed);
    }
  }

  /// Hosts advertise as `CODE|Host name`.
  DiscoveredRoom? _parseAdvertisement(PeerId peerId, String advertised) {
    final parts = advertised.split('|');
    if (parts.isEmpty) return null;

    final code = RoomCode.normalise(parts.first);
    if (!RoomCode.isWellFormed(code)) return null;

    return DiscoveredRoom(
      peerId: peerId,
      roomCode: code,
      hostName: parts.length > 1 ? parts[1] : 'Host',
    );
  }

  void _onMessage(TransportMessage raw) {
    final NetMessage message;
    try {
      message = NetMessage.fromJson(raw.payload);
    } on ArgumentError {
      return;
    }

    switch (message) {
      case Welcome(:final yourPlayerId, :final roomCode, :final wasRejoin):
        _myPlayerId = yourPlayerId;
        _roomCode = roomCode;
        _setStatus(ClientStatus.inLobby);
        if (wasRejoin) _notices.add('Welcome back — your seat was held');
        // We're in. Scanning from here on is pure battery drain, and Nearby
        // warns it degrades the connection we just made.
        _transport.stopDiscovery();

      case JoinRejected(:final reason):
        _lastError = reason;
        _setStatus(ClientStatus.rejected);

      case LobbyUpdate():
        _lobbyChanges.add(message);
        if (_status == ClientStatus.inLobby ||
            _status == ClientStatus.waitingForWelcome) {
          _setStatus(ClientStatus.inLobby);
        }

      case GameStarted():
        _gameStarts.add(message);
        _setStatus(ClientStatus.inGame);

      case ViewUpdate():
        _viewUpdates.add(message);

      case MoveRejectedNotice(:final reason):
        _notices.add(reason);

      case HostLeft():
        _setStatus(ClientStatus.hostGone);

      case Ping():
        break;

      // Client → host messages. Receiving one means something is badly wrong,
      // but it is not worth crashing a party over.
      case ClientHello():
      case MoveRequest():
        break;
    }
  }

  void _setStatus(ClientStatus status) {
    _status = status;
    _statusChanges.add(status);
  }

  Future<void> stop() async {
    await _messageSub?.cancel();
    await _eventSub?.cancel();
    await _transport.stop();
    await _statusChanges.close();
    await _lobbyChanges.close();
    await _roomsChanges.close();
    await _gameStarts.close();
    await _viewUpdates.close();
    await _notices.close();
  }
}
