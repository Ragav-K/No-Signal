// PURE DART. No Flutter imports.
import '../core/player.dart';
import 'transport.dart';

/// One seat at the host's table.
class Seat {
  final PlayerId playerId;
  final String name;
  final bool isHost;

  /// The device currently occupying this seat, or null while it's empty and
  /// being held open.
  final PeerId? peerId;

  /// When the occupant dropped, in milliseconds since epoch. Null while
  /// connected.
  final int? vacatedAtMillis;

  const Seat({
    required this.playerId,
    required this.name,
    required this.isHost,
    this.peerId,
    this.vacatedAtMillis,
  });

  bool get connected => peerId != null;

  Seat copyWith({
    PeerId? peerId,
    int? vacatedAtMillis,
    bool clearPeer = false,
    bool clearVacated = false,
  }) => Seat(
    playerId: playerId,
    name: name,
    isHost: isHost,
    peerId: clearPeer ? null : (peerId ?? this.peerId),
    vacatedAtMillis: clearVacated
        ? null
        : (vacatedAtMillis ?? this.vacatedAtMillis),
  );
}

/// What happened when somebody tried to get in.
sealed class JoinOutcome {
  const JoinOutcome();
}

final class JoinedNewSeat extends JoinOutcome {
  final Seat seat;
  const JoinedNewSeat(this.seat);
}

final class Rejoined extends JoinOutcome {
  final Seat seat;
  const Rejoined(this.seat);
}

final class JoinDenied extends JoinOutcome {
  final String reason;
  const JoinDenied(this.reason);
}

/// Who is in the room, and who is allowed back in.
///
/// Pure logic, deliberately separated from the radio: every awkward case here —
/// a name colliding with a held seat, a rejoin arriving one second too late,
/// two phones claiming the same name — is a rule, not a networking problem, and
/// rules are worth testing without hardware.
class HostRoster {
  HostRoster({
    required String hostName,
    required this.maxPlayers,
    int Function()? clock,
  }) : _now = clock ?? (() => DateTime.now().millisecondsSinceEpoch) {
    _seats.add(
      Seat(
        playerId: _mintId(hostName),
        name: hostName,
        isHost: true,
        // Architecture rule #4: the host occupies a seat exactly like anybody
        // else. Their "connection" is a null peer that never drops, but every
        // other piece of logic treats them as one more player.
        peerId: kHostPeerId,
      ),
    );
  }

  /// The host's own pseudo-peer. Never appears on the radio; it exists so the
  /// host can be addressed by the same code that addresses clients.
  static const kHostPeerId = 'host';

  /// How long a seat is held for someone who dropped.
  ///
  /// Long enough to walk out of range, notice, and come back; short enough that
  /// a group who has given up on someone isn't stuck with a ghost.
  static const kRejoinGraceMillis = 60000;

  final int maxPlayers;
  final int Function() _now;
  final List<Seat> _seats = [];
  var _idCounter = 0;

  List<Seat> get seats => List.unmodifiable(_seats);

  Seat get hostSeat => _seats.firstWhere((s) => s.isHost);

  List<Seat> get connectedSeats => _seats.where((s) => s.connected).toList();

  /// Seats being held open for someone who dropped and might come back.
  List<Seat> get heldSeats => _seats.where((s) => !s.connected).toList();

  PlayerId _mintId(String name) => 'net${_idCounter++}';

  Seat? seatForPeer(PeerId peerId) {
    for (final s in _seats) {
      if (s.peerId == peerId) return s;
    }
    return null;
  }

  Seat? seatForPlayer(PlayerId playerId) {
    for (final s in _seats) {
      if (s.playerId == playerId) return s;
    }
    return null;
  }

  /// Somebody said hello.
  ///
  /// Rejoin is matched on **name**, because that is the only identity a player
  /// can reproduce after their phone dropped. Nearby hands out a fresh endpoint
  /// id on every reconnect, so peer id is useless for this — which is exactly
  /// why [Seat] keeps the two separate.
  JoinOutcome join({required PeerId peerId, required String rawName}) {
    final name = rawName.trim();
    if (name.isEmpty) return const JoinDenied('Enter a name first');
    if (name.length > 20) return const JoinDenied('That name is too long');

    // Prune before matching, so an expired hold doesn't shadow a fresh join.
    pruneExpiredHolds();

    if (seatForPeer(peerId) != null) {
      return const JoinDenied('You are already in this room');
    }

    final existing = _indexOfName(name);

    if (existing != -1) {
      final seat = _seats[existing];

      if (seat.connected) {
        // Someone with that name is sitting right there. Two Sams have to sort
        // it out between themselves — silently renaming one would be worse.
        return const JoinDenied(
          'Somebody in the room is already using that name',
        );
      }

      _seats[existing] = seat.copyWith(peerId: peerId, clearVacated: true);
      return Rejoined(_seats[existing]);
    }

    if (_seats.length >= maxPlayers) {
      return JoinDenied('The room is full ($maxPlayers players)');
    }

    final seat = Seat(
      playerId: _mintId(name),
      name: name,
      peerId: peerId,
      isHost: false,
    );
    _seats.add(seat);
    return JoinedNewSeat(seat);
  }

  /// A link dropped. The seat is held, not removed.
  ///
  /// Returns the seat that was vacated, or null if the peer wasn't seated.
  Seat? markDisconnected(PeerId peerId) {
    final i = _seats.indexWhere((s) => s.peerId == peerId);
    if (i == -1) return null;

    _seats[i] = _seats[i].copyWith(clearPeer: true, vacatedAtMillis: _now());
    return _seats[i];
  }

  /// Drop seats whose grace period has run out.
  ///
  /// Returns the seats that were removed, so the host can announce them.
  List<Seat> pruneExpiredHolds() {
    final now = _now();
    final expired = _seats
        .where(
          (s) =>
              !s.isHost &&
              !s.connected &&
              s.vacatedAtMillis != null &&
              now - s.vacatedAtMillis! >= kRejoinGraceMillis,
        )
        .toList();

    for (final seat in expired) {
      _seats.removeWhere((s) => s.playerId == seat.playerId);
    }
    return expired;
  }

  /// Milliseconds left on a held seat, or null if it isn't being held.
  int? holdRemainingMillis(PlayerId playerId) {
    final seat = seatForPlayer(playerId);
    if (seat == null || seat.connected || seat.vacatedAtMillis == null) {
      return null;
    }
    final left = kRejoinGraceMillis - (_now() - seat.vacatedAtMillis!);
    return left < 0 ? 0 : left;
  }

  /// Remove somebody permanently — the host kicking a seat, not a dropout.
  bool removeSeat(PlayerId playerId) {
    if (hostSeat.playerId == playerId) return false;
    final before = _seats.length;
    _seats.removeWhere((s) => s.playerId == playerId);
    return _seats.length != before;
  }

  /// The roster as players, for handing to an engine.
  List<Player> toPlayers() => [
    for (final s in _seats) Player(id: s.playerId, name: s.name),
  ];

  int _indexOfName(String name) =>
      _seats.indexWhere((s) => s.name.toLowerCase() == name.toLowerCase());
}
