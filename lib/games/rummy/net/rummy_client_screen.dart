import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/player.dart';
import '../../../net/client_session.dart';
import '../../../net/protocol.dart';
import '../rummy_engine.dart';
import '../rummy_state.dart';
import '../rummy_table.dart';

/// A client's side of a networked Rummy round.
///
/// It holds one [RummyView] — its own hand and the public table — and nothing
/// else. There is no deck here, no other player's cards, and no local copy of
/// the rules being run in parallel: the engine appears only as `viewFromJson`,
/// a decoder.
///
/// The one thing this client does compute locally is what its *own* groups
/// add up to, so the arrangement panel can label them as you build. That is
/// [classifyMeld] on cards the player already holds — it reveals nothing — and
/// the host still checks the whole declaration itself before the round ends.
/// A client's opinion about its own hand never decides anything.
class RummyClientScreen extends StatefulWidget {
  final ClientSession session;
  final GameStarted start;

  const RummyClientScreen({
    super.key,
    required this.session,
    required this.start,
  });

  @override
  State<RummyClientScreen> createState() => _RummyClientScreenState();
}

class _RummyClientScreenState extends State<RummyClientScreen> {
  static const _engine = RummyEngine();

  final _subs = <StreamSubscription<Object?>>[];

  RummyView? _view;
  String? _notice;
  bool _hostGone = false;

  late final Map<PlayerId, String> _names = {
    for (final seat in widget.start.seats) seat.playerId: seat.name,
  };

  @override
  void initState() {
    super.initState();

    _subs.addAll([
      widget.session.viewUpdates.listen((update) {
        if (update.gameId != widget.start.gameId) return;
        if (!mounted) return;
        setState(() {
          _view = _engine.viewFromJson(update.view);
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

    if (view == null || me == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Rummy')),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 20),
              Text('Waiting for your hand…'),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Rummy')),
      body: SafeArea(
        child: RummyTable(
          view: view,
          me: me,
          nameOf: (id) => _names[id] ?? 'Player',
          notice: _notice,
          // Every move goes to the host, which checks that the name inside it
          // matches this connection before it touches a single card. See
          // `RummyEngine.authorityOf`.
          onMove: (move) => widget.session.sendMove(
            gameId: widget.start.gameId,
            move: _engine.moveToJson(move),
          ),
        ),
      ),
    );
  }

  Widget _buildHostGone(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Rummy')),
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
}
