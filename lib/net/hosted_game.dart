import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/game_engine.dart';
import '../core/player.dart';
import '../shell/game_controller.dart';
import 'host_session.dart';

/// Runs one game across the radio, from the host's device.
///
/// This is the join between the two halves of the app, and it is deliberately
/// tiny: the transport layer knows nothing about games, the game layer knows
/// nothing about radios, and this class is the forty lines that let them work
/// together without either learning the other's job.
///
/// It is generic over the engine's types, so it hosts *any* game. Step 9 uses
/// it for Imposter; UNO and Rummy will use the same class unchanged.
///
/// ## Architecture rule #4, made real
///
/// A remote move arrives as [HostedMove] and goes through
/// `controller.submit`. The host's own move, from [submitLocal], goes through
/// `controller.submit`. **The same line of code.** There is no host-only path
/// that could drift from the client path, because there is no host-only path.
///
/// ## Architecture rule #3, across the wire
///
/// After every accepted move, each connected client is sent
/// `engine.viewFor(theirPlayerId)` — computed separately, per player, and
/// serialised individually. The host's own view is never transmitted; their UI
/// reads it locally through the same controller.
class HostedGame<S extends Object, M extends Object, V extends Object>
    extends ChangeNotifier {
  /// Session and controller are positional because Dart only allows
  /// `this._field` on positional parameters, and both stay private: nothing
  /// outside this class should reach past it to the radio or the engine.
  HostedGame(this._session, this._controller, {required this.gameId}) {
    _moveSub = _session.moveRequests.listen(_onRemoteMove);
    _lobbySub = _session.lobbyChanges.listen((_) {
      // Somebody joined, dropped or came back — push the world at them so a
      // rejoining player's screen is correct immediately rather than after
      // the next move.
      _pushViews();
      notifyListeners();
    });
  }

  final HostSession _session;
  final GameController<S, M, V> _controller;
  final String gameId;

  StreamSubscription<HostedMove>? _moveSub;
  StreamSubscription<Object?>? _lobbySub;

  /// Rejections the host should see, for their own moves only.
  String? lastRejection;

  PlayerId get hostPlayerId => _session.hostPlayerId;

  List<Player> get players => _controller.players;

  bool get isComplete => _controller.isComplete;

  Map<PlayerId, int> get roundScores => _controller.roundScores;

  /// The host's own filtered view — same call every client's view comes from.
  V get hostView => _controller.viewFor(hostPlayerId);

  V viewFor(PlayerId id) => _controller.viewFor(id);

  /// Tell everyone the round has begun, then send each player their view.
  void start({required int seed}) {
    _session.announceGameStart(gameId: gameId, seed: seed);
    _pushViews();
    notifyListeners();
  }

  /// The host making a move on their own device.
  bool submitLocal(M move) {
    final ok = _controller.submit(move);
    lastRejection = ok ? null : _controller.lastRejection;
    _pushViews();
    notifyListeners();
    return ok;
  }

  void _onRemoteMove(HostedMove request) {
    if (request.gameId != gameId) return;

    final M move;
    try {
      move = _controller.engine.moveFromJson(request.move);
    } on ArgumentError catch (e) {
      // A move this build does not understand. Tell the sender rather than
      // dropping it silently, and carry on — one confused client must never
      // take the room down.
      _session.rejectMove(
        toPeer: request.fromPeerId,
        reason: 'That move was not understood ($e)',
      );
      return;
    }

    // Does the move's author match the seat the packet arrived on?
    //
    // Everything below this line trusts the move. Nothing above it should:
    // `fromPlayerId` is assigned by the roster when a seat connects and cannot
    // be chosen by the sender, but the *contents* of the move are whatever the
    // client felt like typing. Without this check a client can cast another
    // player's vote, or in a card game play a card out of somebody else's
    // hand.
    final refusal = _authorityRefusal(_controller.authorityOf(move), request);
    if (refusal != null) {
      _session.rejectMove(toPeer: request.fromPeerId, reason: refusal);
      // Resend the truth. If this was an honest client running ahead of a
      // stale view rather than a cheat, the correction fixes it.
      _pushViews();
      return;
    }

    // The identical call the host's own moves make.
    final accepted = _controller.submit(move);

    if (!accepted) {
      _session.rejectMove(
        toPeer: request.fromPeerId,
        reason: _controller.lastRejection ?? 'Move not allowed',
      );
      // Still push: the client's screen may be out of date, and the surest fix
      // for a client that thinks it can do something it cannot is to resend
      // the truth.
    }

    _pushViews();
    notifyListeners();
  }

  /// Null if [authority] permits [request], otherwise the reason to send back.
  ///
  /// Note that [submitLocal] does not consult this. The host is the authority;
  /// checking their own moves against themselves would only ever catch a bug
  /// in this app's own UI, and it would break the one property that makes
  /// [HostOnly] meaningful.
  String? _authorityRefusal(MoveAuthority authority, HostedMove request) =>
      switch (authority) {
        AuthoredBy(:final playerId) when playerId != request.fromPlayerId =>
          'That move is not yours to make',
        HostOnly() => 'Only the host can do that',
        _ => null,
      };

  /// Send every connected client their own view.
  ///
  /// Note there is no broadcast here and no shared payload — one
  /// `viewFor` call and one `sendView` per player. Doing this any other way is
  /// how a game leaks.
  void _pushViews() {
    for (final seat in _session.seats) {
      if (seat.isHost || !seat.connected) continue;
      _session.sendView(
        toPlayer: seat.playerId,
        gameId: gameId,
        view: _controller.engine.viewToJson(_controller.viewFor(seat.playerId)),
      );
    }
  }

  @override
  void dispose() {
    _moveSub?.cancel();
    _lobbySub?.cancel();
    _controller.dispose();
    super.dispose();
  }
}
