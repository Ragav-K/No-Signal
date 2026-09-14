import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../nearby_permissions.dart';

/// Explains what the app is about to ask for, *before* the system dialogs.
///
/// This screen exists because of one prompt in particular: on Android 11 and
/// below, scanning for nearby phones requires the **location** permission. A
/// party game asking to know where you are, with no explanation, is exactly
/// the moment a reasonable person taps Deny and never comes back.
///
/// Android's own dialog gives us no room to explain, so the explanation has to
/// come first, in our words, with the reason for each item spelled out.
class PermissionGate extends StatefulWidget {
  /// Shown once every permission is granted.
  final WidgetBuilder builder;

  const PermissionGate({super.key, required this.builder});

  @override
  State<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends State<PermissionGate> {
  static const _permissions = NearbyPermissions();

  bool _checking = true;
  bool _granted = false;
  bool _asked = false;
  List<Permission> _needed = const [];
  List<Permission> _stillMissing = const [];

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final needed = await _permissions.required();
    final granted = await _permissions.allGranted();
    if (!mounted) return;
    setState(() {
      _needed = needed;
      _granted = granted;
      _checking = false;
    });
  }

  Future<void> _request() async {
    setState(() => _checking = true);
    final missing = await _permissions.request();
    if (!mounted) return;
    setState(() {
      _stillMissing = missing;
      _granted = missing.isEmpty;
      _asked = true;
      _checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_granted) return widget.builder(context);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Before we start')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(Icons.wifi_tethering, size: 56, color: scheme.primary),
            const SizedBox(height: 16),
            Text(
              'Playing across phones needs a few permissions',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your phones talk to each other directly over Bluetooth and '
              'Wi-Fi Direct. Nothing goes to the internet — there is no '
              'server, no account and no data leaves the room.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            for (final permission in _needed)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                color: scheme.surfaceContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        NearbyPermissions.label(permission),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        NearbyPermissions.reason(permission),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_asked && _stillMissing.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Still missing',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _stillMissing.map(NearbyPermissions.label).join(', '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // If they ticked "don't ask again", the system dialog will
                    // never appear again and only Settings can undo it.
                    OutlinedButton(
                      onPressed: openAppSettings,
                      child: const Text('Open app settings'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _request,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: Text(_asked ? 'Ask again' : 'Continue'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    );
  }
}
