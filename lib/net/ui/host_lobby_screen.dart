import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:math';

import '../../shell/screens/category_picker_screen.dart';
import '../host_session.dart';
import '../networked_games.dart';
import '../nearby_transport.dart';
import '../roster.dart';
import 'net_service.dart';

/// The host's lobby: the code, who's in, and the button that starts a round.
class HostLobbyScreen extends StatefulWidget {
  final String hostName;

  const HostLobbyScreen({super.key, required this.hostName});

  @override
  State<HostLobbyScreen> createState() => _HostLobbyScreenState();
}

class _HostLobbyScreenState extends State<HostLobbyScreen> {
  HostSession? _session;
  StreamSubscription<List<Seat>>? _lobbySub;
  List<Seat> _seats = const [];
  String? _error;

  /// Ticks so held-seat countdowns visibly move.
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _startHosting();
  }

  Future<void> _startHosting() async {
    final session = HostSession(
      NearbyTransport(serviceId: kNearbyServiceId),
      hostName: widget.hostName,
      maxPlayers: kMaxNetworkPlayers,
    );

    _lobbySub = session.lobbyChanges.listen((seats) {
      if (mounted) setState(() => _seats = seats);
    });

    try {
      await session.start();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
      return;
    }

    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });

    if (mounted) {
      setState(() {
        _session = session;
        _seats = session.seats;
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _lobbySub?.cancel();
    _session?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final session = _session;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmClose();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Your room'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _confirmClose,
          ),
        ),
        body: SafeArea(
          child: _error != null
              ? _Error(message: _error!)
              : session == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    _CodeCard(code: session.roomCode),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Text('In the room', style: theme.textTheme.titleSmall),
                        const Spacer(),
                        Text(
                          '${_seats.length} / $kMaxNetworkPlayers',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final seat in _seats)
                      _SeatTile(
                        seat: seat,
                        holdRemaining: _holdLabel(seat),
                        onKick: seat.isHost
                            ? null
                            : () => session.kick(seat.playerId),
                      ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.wifi_tethering,
                            color: scheme.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Others can take 10–20 seconds to find you. '
                              'Keep the phones within a few metres.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Builder(
                      builder: (context) {
                        final connected = _seats
                            .where((s) => s.connected)
                            .length;

                        // One row per networked game, straight off the
                        // registry. This screen no longer knows that Imposter
                        // or Ludo exist.
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final game in kNetworkedGames) ...[
                              _StartButton(
                                game: game,
                                blockedReason: game.blockedReason(connected),
                                onStart: () => _start(session, game),
                              ),
                              const SizedBox(height: 10),
                            ],
                            const SizedBox(height: 2),
                            Text(
                              'Only players who are connected right now can '
                              'be dealt in.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// Pick content if the game wants it, then hand over to its host screen.
  ///
  /// Generic: the lobby asks the game what it needs and builds whatever it
  /// returns.
  Future<void> _start(HostSession session, NetworkedGame game) async {
    String? categoryId;
    String? difficulty;

    if (game.usesCategories) {
      final picked = await Navigator.push<PickedContent>(
        context,
        MaterialPageRoute(
          builder: (_) => CategoryPickerScreen(
            gameTitle: game.title,
            showDifficulty: game.usesDifficulty,
          ),
        ),
      );
      if (picked == null || !mounted) return;
      categoryId = picked.categoryId;
      difficulty = picked.difficulty;
    }

    if (!mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => game.buildHost(
          session,
          Random().nextInt(1 << 32),
          categoryId,
          difficulty,
        ),
      ),
    );
  }

  String? _holdLabel(Seat seat) {
    if (seat.connected) return null;
    // The roster is the source of truth for the countdown; reading it here
    // keeps the 60-second rule in exactly one place.
    final remaining = seat.vacatedAtMillis == null
        ? null
        : HostRoster.kRejoinGraceMillis -
              (DateTime.now().millisecondsSinceEpoch - seat.vacatedAtMillis!);
    if (remaining == null) return 'disconnected';
    final seconds = (remaining / 1000).ceil();
    return seconds > 0 ? 'holding seat · ${seconds}s' : 'leaving…';
  }

  Future<void> _confirmClose() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Close the room?'),
        content: const Text(
          'Everyone will be disconnected. There is no host migration — '
          'the room ends when you leave.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Close room'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }
}

class _CodeCard extends StatelessWidget {
  final String code;
  const _CodeCard({required this.code});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Text(
            'Read this out',
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            // Spaced out so it's read one character at a time rather than as
            // a word — "K, 7, N, P" travels across a noisy room better.
            code.split('').join(' '),
            style: theme.textTheme.displayMedium?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: 4,
              color: scheme.onPrimaryContainer,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Code copied')));
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy'),
          ),
        ],
      ),
    );
  }
}

class _SeatTile extends StatelessWidget {
  final Seat seat;
  final String? holdRemaining;
  final VoidCallback? onKick;

  const _SeatTile({
    required this.seat,
    required this.holdRemaining,
    required this.onKick,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: scheme.surfaceContainer,
      child: ListTile(
        leading: Icon(
          seat.isHost ? Icons.star : Icons.person,
          color: seat.connected ? scheme.primary : scheme.onSurfaceVariant,
        ),
        title: Text(
          seat.name,
          style: TextStyle(
            color: seat.connected ? null : scheme.onSurfaceVariant,
          ),
        ),
        subtitle: Text(
          seat.isHost ? 'Host (you)' : holdRemaining ?? 'connected',
          style: theme.textTheme.bodySmall?.copyWith(
            color: seat.connected ? scheme.onSurfaceVariant : scheme.error,
          ),
        ),
        trailing: onKick == null
            ? null
            : IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.person_remove_outlined),
                onPressed: onKick,
              ),
      ),
    );
  }
}

class _Error extends StatelessWidget {
  final String message;
  const _Error({required this.message});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.error_outline,
          size: 48,
          color: Theme.of(context).colorScheme.error,
        ),
        const SizedBox(height: 16),
        Text(
          'Could not start the room',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

/// One game's row in the lobby.
class _StartButton extends StatelessWidget {
  final NetworkedGame game;
  final String? blockedReason;
  final VoidCallback onStart;

  const _StartButton({
    required this.game,
    required this.blockedReason,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    // Blocked games stay visible with the reason on them, the same way the
    // home screen handles a game you are short a player for. A button that
    // vanishes looks like a bug.
    return FilledButton.tonal(
      onPressed: blockedReason == null ? onStart : null,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
      child: Text(
        blockedReason == null
            ? 'Start ${game.title}'
            : '${game.title} $blockedReason',
      ),
    );
  }
}
