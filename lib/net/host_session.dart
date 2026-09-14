// PURE DART. No Flutter imports.
import 'dart:async';

import '../core/player.dart';
import 'protocol.dart';
import 'room_code.dart';
import 'roster.dart';
import 'transport.dart';

/// The host half of a room.
///
/// Owns the roster, validates everything, and is the only device that ever
/// holds authoritative state.
///
/// **Star topology, enforced here.** Clients only ever have one connection —
/// to this device — so a client physically cannot address another client. That
/// isn't a policy the clients cooperate with; it falls out of the topology, and
/// [HostSession] is the only thing that ever calls [Transport.broadcast].
///
/// **No host migration.** If this device leaves, the room ends and everyone is
/// told plainly. Migration would mean transferring authoritative state to a
/// device that has only ever seen filtered views of it — which is either
/// impossible or requires shipping every client the full state all along,
/// defeating rule #3. A clear ending beats a subtle lie.
class HostSession {
  /// The transport is positional because Dart only allows `this._field` on
  /// positional parameters, and the field is private because nothing outside
  /// this class should be reaching the radio directly.
  HostSession(
    this._transport, {
    required String hostName,
    required int maxPlayers,
    String? roomCode,
    int Function()? clock,
  }) : roomCode = roomCode ?? RoomCode.generate(),
       _roster = HostRoster(
         hostName: hostName,
         maxPlayers: maxPlayers,
         clock: clock,
       );

  final Transport _transport;
  final HostRoster _roster;

  /// The four characters people read out.
  final String roomCode;

  final _lobbyChanges = StreamController<List<Seat>>.broadcast();

  /// Moves that arrived from clients and passed the plumbing checks.
  ///
  /// Deliberately *not* applied here. This class knows nothing about games —
  /// Step 9 wires this stream to a [GameController], which is the thing that
  /// owns `applyMove`. Keeping the split means the transport layer never grows
  /// game knowledge, and the game layer never grows radio knowledge.
  final _moveRequests = StreamController<HostedMove>.broadcast();

  StreamSubscription<TransportMessage>? _messageSub;
  StreamSubscription<TransportEvent>? _eventSub;
  Timer? _pruneTimer;

  /// The room, whenever it changes.
  Stream<List<Seat>> get lobbyChanges => _lobbyChanges.stream;

  /// Validated move requests, tagged with who sent them.
  Stream<HostedMove> get moveRequests => _moveRequests.stream;

  List<Seat> get seats => _roster.seats;

  Seat get hostSeat => _roster.hostSeat;

  PlayerId get hostPlayerId => _roster.hostSeat.playerId;

  List<Player> get players => _roster.toPlayers();

  /// Start advertising.
  ///
  /// The advertised name carries the room code, because Nearby gives exactly
  /// one string to broadcast and clients need the code before any connection
  /// exists to send it over.
  Future<void> start() async {
    _messageSub = _transport.messages.listen(_onMessage);
    _eventSub = _transport.events.listen(_onEvent);

    // Held seats expire on a timer rather than only on the next event,
    // otherwise a room where nothing happens never notices the grace period
    // running out.
    _pruneTimer = Timer.periodic(const Duration(seconds: 5), (_) => _prune());

    await _transport.startHosting(
      advertisedName: '$roomCode|${_roster.hostSeat.name}',
    );
    _publishLobby();
  }

  void _onEvent(TransportEvent event) {
    switch (event) {
      case PeerDisconnected(:final peerId):
        final seat = _roster.markDisconnected(peerId);
        if (seat != null) _publishLobby();

      case PeerConnected():
      // Nothing to do yet — a connected peer isn't a player until it says
      // hello with a name. Seating them here would create nameless ghosts
      // whenever a connection half-completes.

      case PeerDiscovered():
      case PeerLost():
      case TransportFailed():
        break;
    }
  }

  void _onMessage(TransportMessage raw) {
    final NetMessage message;
    try {
      message = NetMessage.fromJson(raw.payload);
    } on ArgumentError catch (e) {
      // A malformed packet must never take the host down mid-party. Ignore it
      // and carry on — the sender is either an older build or corrupted.
      _send(raw.from, JoinRejected('Unreadable message: $e'));
      return;
    }

    switch (message) {
      case ClientHello(:final playerName, :final protocolVersion):
        _handleHello(raw.from, playerName, protocolVersion);

      case MoveRequest(:final gameId, :final move):
        final seat = _roster.seatForPeer(raw.from);
        if (seat == null) {
          _send(raw.from, const MoveRejectedNotice('You are not in this room'));
          return;
        }
        _moveRequests.add(
          HostedMove(
            fromPlayerId: seat.playerId,
            fromPeerId: raw.from,
            gameId: gameId,
            move: move,
          ),
        );

      case Ping():
        break;

      // Everything else is host → client. A client sending one is either
      // confused or hostile; either way it is not obeyed.
      case Welcome():
      case JoinRejected():
      case LobbyUpdate():
      case GameStarted():
      case ViewUpdate():
      case MoveRejectedNotice():
      case HostLeft():
        break;
    }
  }

  void _handleHello(PeerId peer, String name, int version) {
    if (version != kProtocolVersion) {
      _send(
        peer,
        JoinRejected(
          'Different app version — the host is on v$kProtocolVersion, '
          'you are on v$version',
        ),
      );
      return;
    }

    final outcome = _roster.join(peerId: peer, rawName: name);

    switch (outcome) {
      case JoinedNewSeat(:final seat):
        _send(
          peer,
          Welcome(
            yourPlayerId: seat.playerId,
            roomCode: roomCode,
            wasRejoin: false,
          ),
        );
        _publishLobby();

      case Rejoined(:final seat):
        _send(
          peer,
          Welcome(
            yourPlayerId: seat.playerId,
            roomCode: roomCode,
            wasRejoin: true,
          ),
        );
        _publishLobby();

      case JoinDenied(:final reason):
        _send(peer, JoinRejected(reason));
    }
  }

  void _prune() {
    final dropped = _roster.pruneExpiredHolds();
    if (dropped.isNotEmpty) _publishLobby();
  }

  /// Tell the room who's in it.
  void _publishLobby() {
    final update = LobbyUpdate(roomCode: roomCode, seats: _lobbySeats());
    _lobbyChanges.add(_roster.seats);
    _broadcast(update);
  }

  List<LobbySeat> _lobbySeats() => [
    for (final s in _roster.seats)
      LobbySeat(
        playerId: s.playerId,
        name: s.name,
        isHost: s.isHost,
        connected: s.connected,
      ),
  ];

  /// Deal a round. Clients switch to the game screen.
  void announceGameStart({required String gameId, required int seed}) {
    _broadcast(GameStarted(gameId: gameId, seed: seed, seats: _lobbySeats()));
  }

  /// Ship one player their own filtered view.
  ///
  /// Per-peer on purpose. Broadcasting a view would hand every client the same
  /// payload and quietly undo architecture rule #3 — so this method takes a
  /// single player and there is no plural version of it.
  void sendView({
    required PlayerId toPlayer,
    required String gameId,
    required Map<String, Object?> view,
  }) {
    final seat = _roster.seatForPlayer(toPlayer);
    // The host's own view never goes near the radio; their UI reads it locally
    // through the same GameController every client's host does.
    if (seat == null || seat.isHost || !seat.connected) return;

    _send(seat.peerId!, ViewUpdate(gameId: gameId, view: view));
  }

  /// Tell one client their move bounced.
  void rejectMove({required PeerId toPeer, required String reason}) {
    _send(toPeer, MoveRejectedNotice(reason));
  }

  bool kick(PlayerId playerId) {
    final removed = _roster.removeSeat(playerId);
    if (removed) _publishLobby();
    return removed;
  }

  void _send(PeerId to, NetMessage message) {
    _transport.send(to, message.toJson());
  }

  void _broadcast(NetMessage message) {
    _transport.broadcast(message.toJson());
  }

  /// End the room, politely.
  ///
  /// The [HostLeft] goes out *before* the radio comes down, so clients get a
  /// sentence instead of a silent disconnect. Without this they'd see a
  /// generic "connection lost" and start blaming their phones.
  Future<void> stop() async {
    _broadcast(const HostLeft());

    // Give the message a moment to actually leave before tearing down.
    await Future<void>.delayed(const Duration(milliseconds: 150));

    _pruneTimer?.cancel();
    await _messageSub?.cancel();
    await _eventSub?.cancel();
    await _transport.stop();
    await _lobbyChanges.close();
    await _moveRequests.close();
  }
}

/// A move that arrived from a client and is ready to be validated by an engine.
class HostedMove {
  final PlayerId fromPlayerId;
  final PeerId fromPeerId;
  final String gameId;
  final Map<String, Object?> move;

  const HostedMove({
    required this.fromPlayerId,
    required this.fromPeerId,
    required this.gameId,
    required this.move,
  });
}
