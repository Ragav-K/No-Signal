import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../games/imposter/net/imposter_client_screen.dart';
import '../../games/ludo/net/ludo_client_screen.dart';
import '../../games/snakes/net/snakes_client_screen.dart';
import '../../games/tambola/net/tambola_client_screen.dart';
import '../../games/rummy/net/rummy_client_screen.dart';
import '../../games/uno/net/uno_client_screen.dart';
import '../client_session.dart';
import '../nearby_transport.dart';
import '../protocol.dart';
import '../room_code.dart';
import 'net_service.dart';

/// Type the code, or pick the room off the list.
///
/// Both paths exist on purpose. The code is the primary route because it's how
/// a group actually coordinates ("we're K7NP"), but somebody will always
/// mistype it, and a visible list of rooms in range turns a dead end into one
/// extra tap.
class JoinScreen extends StatefulWidget {
  final String playerName;

  const JoinScreen({super.key, required this.playerName});

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  late ClientSession _session;
  final _codeController = TextEditingController();

  final _subs = <StreamSubscription<Object?>>[];
  List<DiscoveredRoom> _rooms = const [];
  ClientStatus _status = ClientStatus.idle;
  LobbyUpdate? _lobby;
  String? _notice;

  /// How long we've been scanning, so the UI can say "this takes a while"
  /// rather than looking hung.
  int _searchSeconds = 0;
  Timer? _searchTimer;

  @override
  void initState() {
    super.initState();
    _session = ClientSession(
      NearbyTransport(serviceId: kNearbyServiceId),
      playerName: widget.playerName,
    );

    _subs.addAll([
      _session.roomsChanges.listen((r) {
        if (mounted) setState(() => _rooms = r);
      }),
      _session.statusChanges.listen((s) {
        if (mounted) setState(() => _status = s);
      }),
      _session.lobbyChanges.listen((l) {
        if (mounted) setState(() => _lobby = l);
      }),
      _session.notices.listen((n) {
        if (mounted) setState(() => _notice = n);
      }),
      // The host dealt. Everything about which game to open is decided by the
      // gameId on the wire, so adding a second networked game later means one
      // more case here and nothing else.
      _session.gameStarts.listen(_openGame),
    ]);

    _startSearching();
  }

  Future<void> _startSearching() async {
    await _session.startSearching();
    _searchTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _searchSeconds++);
    });
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    _session.stop();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _openGame(GameStarted start) async {
    if (!mounted) return;

    final screen = switch (start.gameId) {
      'imposter' => ImposterClientScreen(session: _session, start: start),
      'uno' => UnoClientScreen(session: _session, start: start),
      'rummy' => RummyClientScreen(session: _session, start: start),
      'ludo' => LudoClientScreen(session: _session, start: start),
      'snakes' => SnakesClientScreen(session: _session, start: start),
      'tambola' => TambolaClientScreen(session: _session, start: start),
      _ => null,
    };

    if (screen == null) {
      // A host running a newer build with a game we do not have. Say so
      // plainly rather than showing a blank screen.
      setState(() {
        _notice =
            'The host started a game this version does not have '
            '(${start.gameId}). Update the app.';
      });
      return;
    }

    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _tryCode() async {
    final found = await _session.joinByCode(_codeController.text);
    if (!found && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No room with that code yet — still looking. '
            'Check the host has opened their room.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Join a room')),
    body: SafeArea(child: _buildBody()),
  );

  Widget _buildBody() => switch (_status) {
    ClientStatus.inLobby || ClientStatus.inGame => _buildLobby(),
    ClientStatus.rejected => _buildRejected(),
    ClientStatus.hostGone => _buildHostGone(),
    ClientStatus.failed => _buildFailed(),
    _ => _buildSearching(),
  };

  // ------------------------------------------------------------- searching

  Widget _buildSearching() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final connecting =
        _status == ClientStatus.connecting ||
        _status == ClientStatus.waitingForWelcome;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          controller: _codeController,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          maxLength: RoomCode.length,
          enabled: !connecting,
          style: theme.textTheme.headlineMedium?.copyWith(
            letterSpacing: 8,
            fontWeight: FontWeight.w800,
          ),
          textAlign: TextAlign.center,
          inputFormatters: [
            UpperCaseFormatter(),
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
          ],
          decoration: const InputDecoration(
            labelText: 'Room code',
            hintText: '– – – –',
            border: OutlineInputBorder(),
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _tryCode(),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: RoomCode.isWellFormed(_codeController.text) && !connecting
              ? _tryCode
              : null,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          child: Text(connecting ? 'Connecting…' : 'Join'),
        ),
        const SizedBox(height: 28),
        Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _searchSeconds < 20
                    ? 'Looking for rooms… (this takes 10–20 seconds)'
                    : 'Still looking. Make sure Bluetooth is on and the '
                          'phones are close together.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (_rooms.isNotEmpty) ...[
          Text('Rooms nearby', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Tap one if the code is hard to read.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (final room in _rooms)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: scheme.surfaceContainer,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Text(
                    room.roomCode.substring(0, 1),
                    style: TextStyle(color: scheme.onPrimaryContainer),
                  ),
                ),
                title: Text(
                  room.roomCode.split('').join(' '),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
                subtitle: Text("${room.hostName}'s room"),
                trailing: const Icon(Icons.chevron_right),
                onTap: connecting ? null : () => _session.joinRoom(room.peerId),
              ),
            ),
        ],
      ],
    );
  }

  // ----------------------------------------------------------------- lobby

  Widget _buildLobby() {
    final theme = Theme.of(context);
    final lobby = _lobby;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (_notice != null)
          Card(
            color: theme.colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(_notice!),
            ),
          ),
        const SizedBox(height: 8),
        Text(
          'You\'re in room ${_session.roomCode ?? ''}',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 20),
        Text('In the room', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        for (final seat in lobby?.seats ?? const <LobbySeat>[])
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            color: theme.colorScheme.surfaceContainer,
            child: ListTile(
              leading: Icon(
                seat.isHost ? Icons.star : Icons.person,
                color: seat.connected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              title: Text(seat.name),
              subtitle: Text(
                seat.isHost
                    ? 'Host'
                    : seat.connected
                    ? (seat.playerId == _session.myPlayerId ? 'You' : '')
                    : 'disconnected',
              ),
            ),
          ),
        const SizedBox(height: 24),
        Center(
          child: Text(
            'Waiting for the host to start…',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------- errors

  Widget _buildRejected() => _Message(
    icon: Icons.block,
    title: 'Could not join',
    body: _session.lastError ?? 'The host turned you away.',
    actionLabel: 'Back',
    onAction: () => Navigator.pop(context),
  );

  /// The message the spec specifically asked for.
  Widget _buildHostGone() => _Message(
    icon: Icons.person_off_outlined,
    title: 'The host ended the game',
    body:
        'The room is closed. Somebody else can start a new one — there is no '
        'way to carry on without the host.',
    actionLabel: 'Back',
    onAction: () => Navigator.pop(context),
  );

  Widget _buildFailed() => _Message(
    icon: Icons.wifi_off,
    title: 'Lost the connection',
    body:
        '${_session.lastError ?? 'Something went wrong.'}\n\n'
        'If you get back within a minute, the host will still be holding '
        'your seat.',
    actionLabel: 'Try again',
    onAction: () {
      Navigator.pop(context);
    },
  );
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;

  const _Message({
    required this.icon,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 56, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            body,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}

/// Codes are upper-case everywhere, so the field shouldn't make people hold
/// shift.
class UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => TextEditingValue(
    text: newValue.text.toUpperCase(),
    selection: newValue.selection,
  );
}
