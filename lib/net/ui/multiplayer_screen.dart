import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/session_controller.dart';
import 'host_lobby_screen.dart';
import 'join_screen.dart';
import 'permission_gate.dart';

/// Host or join. The front door to the networked half of the app.
class MultiplayerScreen extends StatefulWidget {
  const MultiplayerScreen({super.key});

  @override
  State<MultiplayerScreen> createState() => _MultiplayerScreenState();
}

class _MultiplayerScreenState extends State<MultiplayerScreen> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    // Reuse the first name from the pass-and-play roster if there is one —
    // it's almost always this phone's owner, and retyping is friction.
    final session = context.read<SessionController>();
    _nameController = TextEditingController(
      text: session.players.isNotEmpty ? session.players.first.name : '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool get _hasName => _nameController.text.trim().isNotEmpty;

  void _open(Widget Function(String name) build) {
    final name = _nameController.text.trim();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PermissionGate(builder: (_) => build(name)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Play across phones')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.cloud_off, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Phones talk to each other directly. No internet, no '
                      'server, nothing leaves the room.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              maxLength: 20,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Your name',
                helperText:
                    'Other players see this. If you drop out, it is how the '
                    'host holds your seat.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _hasName
                  ? () => _open((name) => HostLobbyScreen(hostName: name))
                  : null,
              icon: const Icon(Icons.wifi_tethering),
              label: const Text('Host a room'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _hasName
                  ? () => _open((name) => JoinScreen(playerName: name))
                  : null,
              icon: const Icon(Icons.login),
              label: const Text('Join a room'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'One phone hosts and everyone else joins with a four-character '
              'code. The host runs the game, so if they leave, the room ends.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
