import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/player.dart';
import '../../../net/client_session.dart';
import '../../../net/protocol.dart';
import '../tambola_engine.dart';
import '../tambola_state.dart';
import '../tambola_table.dart';

/// A client's side of a networked Tambola round.
///
/// It holds one [TambolaView] — its own hand and the public table — and nothing
/// else. There is no deck here, no other player's cards, and no local copy of
/// the rules being run in parallel: the engine appears only as `viewFromJson`,
/// a decoder.
///
/// Your fifteen numbers and nothing else. The other tickets and the order of
/// the bag stay on the host, so there is no reading ahead and no seeing what
/// your neighbour is one number away from.
class TambolaClientScreen extends StatefulWidget {
  final ClientSession session;
  final GameStarted start;

  const TambolaClientScreen({
    super.key,
    required this.session,
    required this.start,
  });

  @override
  State<TambolaClientScreen> createState() => _TambolaClientScreenState();
}

class _TambolaClientScreenState extends State<TambolaClientScreen> {
  static const _engine = TambolaEngine();

  final _subs = <StreamSubscription<Object?>>[];

  TambolaView? _view;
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
        appBar: AppBar(title: const Text('Tambola')),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 20),
              Text('Waiting for the board…'),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Tambola')),
      body: SafeArea(
        child: TambolaTable(
          view: view,
          me: me,
          nameOf: (id) => _names[id] ?? 'Player',
          notice: _notice,
          // Every move goes to the host, which checks that the name inside it
          // matches this connection before it touches a single card. See
          // `TambolaEngine.authorityOf`.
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
      appBar: AppBar(title: const Text('Tambola')),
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
