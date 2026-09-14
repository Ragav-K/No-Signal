import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/player.dart';
import '../../../net/client_session.dart';
import '../../../net/protocol.dart';
import '../imposter_engine.dart';
import '../imposter_state.dart';
import 'imposter_play_screen.dart';

/// A client's side of a networked Imposter round.
///
/// Holds no game state whatsoever. It has the last [ImposterView] the host
/// sent, and a way to ask for a move. If the host says no, a notice appears
/// and the view it pushes afterwards is the correction.
///
/// The engine is present only as a **decoder** — `viewFromJson`. It never
/// applies a move here. A client that simulated the round locally would
/// eventually disagree with the host, and reconciling that is a whole class of
/// bug the design avoids by never starting it.
class ImposterClientScreen extends StatefulWidget {
  final ClientSession session;
  final GameStarted start;

  const ImposterClientScreen({
    super.key,
    required this.session,
    required this.start,
  });

  @override
  State<ImposterClientScreen> createState() => _ImposterClientScreenState();
}

class _ImposterClientScreenState extends State<ImposterClientScreen> {
  static const _engine = ImposterEngine();

  final _subs = <StreamSubscription<Object?>>[];

  ImposterView? _view;
  String? _notice;
  bool _hostGone = false;

  late final List<Player> _players = [
    for (final seat in widget.start.seats)
      Player(id: seat.playerId, name: seat.name),
  ];

  @override
  void initState() {
    super.initState();

    _subs.addAll([
      widget.session.viewUpdates.listen((update) {
        if (update.gameId != widget.start.gameId) return;
        if (!mounted) return;
        setState(() {
          _view = _engine.viewFromJson(update.view);
          // A fresh view means the host has moved on; whatever the last
          // complaint was, it is stale.
          _notice = null;
        });
      }),
      widget.session.notices.listen((n) {
        if (mounted) setState(() => _notice = n);
      }),
      widget.session.statusChanges.listen((s) {
        if (!mounted) return;
        if (s == ClientStatus.hostGone || s == ClientStatus.failed) {
          setState(() => _hostGone = true);
        }
      }),
    ]);
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hostGone) return _buildHostGone(context);

    final view = _view;
    final me = widget.session.myPlayerId;

    // The gap between "the host said we started" and the first view landing.
    // Over Bluetooth this is real, if short.
    if (view == null || me == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Imposter')),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 20),
              Text('Waiting for your word…'),
            ],
          ),
        ),
      );
    }

    return ImposterPlayScreen(
      view: view,
      me: me,
      isHost: false,
      players: _players,
      nameOf: _nameOf,
      // Scores are the host's business. A client showing its own arithmetic
      // could disagree with the room, so it shows nothing rather than
      // something possibly wrong.
      scores: const {},
      notice: _notice,
      onMove: (move) => widget.session.sendMove(
        gameId: widget.start.gameId,
        move: _engine.moveToJson(move),
      ),
    );
  }

  Widget _buildHostGone(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Imposter')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.person_off_outlined,
                size: 56,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 20),
              Text(
                'The host ended the game',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'The round is over. Somebody can start a new room.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 28),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                child: const Text('Leave'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _nameOf(PlayerId id) {
    for (final p in _players) {
      if (p.id == id) return p.name;
    }
    return 'Player';
  }
}
