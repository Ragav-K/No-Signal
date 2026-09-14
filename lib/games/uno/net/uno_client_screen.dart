import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/player.dart';
import '../../../net/client_session.dart';
import '../../../net/protocol.dart';
import '../uno_engine.dart';
import '../uno_state.dart';
import '../uno_table.dart';

/// A client's side of a networked UNO round.
///
/// It holds one [UnoView] — its own hand and the public table — and nothing
/// else. There is no deck here, no other player's cards, and no local copy of
/// the rules being run in parallel: the engine appears only as `viewFromJson`,
/// a decoder.
///
/// That is worth saying plainly for a card game, because the tempting design
/// is the opposite one. Sending everybody the full state and asking each
/// client to render only its own part would be less code and would work
/// perfectly until somebody opened the app in a debugger.
class UnoClientScreen extends StatefulWidget {
  final ClientSession session;
  final GameStarted start;

  const UnoClientScreen({
    super.key,
    required this.session,
    required this.start,
  });

  @override
  State<UnoClientScreen> createState() => _UnoClientScreenState();
}

class _UnoClientScreenState extends State<UnoClientScreen> {
  static const _engine = UnoEngine();

  final _subs = <StreamSubscription<Object?>>[];

  UnoView? _view;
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
        appBar: AppBar(title: const Text('UNO')),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 20),
              Text('Waiting for your cards…'),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('UNO')),
      body: SafeArea(
        child: UnoTable(
          view: view,
          me: me,
          nameOf: (id) => _names[id] ?? 'Player',
          notice: _notice,
          // Every move goes to the host, which checks that the name inside it
          // matches this connection before it touches a single card. See
          // `UnoEngine.authorityOf`.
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
      appBar: AppBar(title: const Text('UNO')),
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
