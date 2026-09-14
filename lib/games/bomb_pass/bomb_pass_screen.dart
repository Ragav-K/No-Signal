import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/round_scores.dart';
import '../../shell/widgets/vote_panel.dart';
import 'bomb_pass_controller.dart';
import 'bomb_pass_state.dart';

/// Bomb pass: ticking -> blaming -> result.
///
/// The screen shows the category and *no numbers whatsoever*. The countdown
/// runs here, off a fuse only the timekeeper's view carries.
class BombPassScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const BombPassScreen({super.key, required this.args});

  /// How often the bomb ticks, in your hand and on the screen.
  ///
  /// **Constant, and it must stay constant.** A real fuse quickens as it burns
  /// down and that is very tempting here, but the fuse length is the one thing
  /// in this game nobody is allowed to know — a tick that sped up would hand
  /// it to anybody counting under their breath. Public so the test that plays
  /// a long fuse against a short one can hold both to the same clock.
  static const tickInterval = Duration(milliseconds: 600);

  @override
  State<BombPassScreen> createState() => _BombPassScreenState();
}

class _BombPassScreenState extends State<BombPassScreen> {
  late BombPassController _game;
  Timer? _fuse;
  Timer? _pulse;
  bool _scoresApplied = false;

  /// Drives the pulsing animation only. Not a countdown display — deliberately
  /// carries no information about how much time is left.
  bool _pulseOn = false;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);
    _startFuse();
  }

  BombPassController _newGame(int seed) {
    final game = BombPassController(
      setup: GameSetup(players: widget.args.players, seed: seed),
    );
    game.addListener(_onChanged);
    return game;
  }

  void _startFuse() {
    // Read the fuse through the timekeeper's view. Any other player's view has
    // null here — the filtering is real, so the screen has to ask the right
    // seat rather than reach into state.
    final fuseMillis = _game.viewFor(_game.timekeeperId).fuseMillis!;

    _fuse = Timer(Duration(milliseconds: fuseMillis), () {
      if (!mounted) return;
      _detonate();
    });

    _pulse = Timer.periodic(BombPassScreen.tickInterval, (_) {
      if (!mounted) return;
      // A tick you can feel through the case. This game is played in a noisy
      // room with the phone changing hands every few seconds, so the thing
      // that carries is the one against your palm — which is also why there
      // is still no audio here and why that is less of a gap than it looks.
      HapticFeedback.selectionClick();
      setState(() => _pulseOn = !_pulseOn);
    });
  }

  /// It went off in somebody's hand.
  ///
  /// Three heavy knocks rather than one, so that the person holding it knows
  /// before they have looked at the screen.
  void _detonate() {
    HapticFeedback.heavyImpact();
    for (final delay in [90, 180]) {
      Future.delayed(Duration(milliseconds: delay), () {
        if (mounted) HapticFeedback.heavyImpact();
      });
    }
    _game.submit(Detonate(_game.timekeeperId));
  }

  void _stopTimers() {
    _fuse?.cancel();
    _pulse?.cancel();
    _fuse = null;
    _pulse = null;
  }

  @override
  void dispose() {
    _stopTimers();
    _game.removeListener(_onChanged);
    _game.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_game.phase != BombPassPhase.ticking) _stopTimers();
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _game.phase == BombPassPhase.result,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _confirmQuit();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Bomb pass'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _game.phase == BombPassPhase.result
              ? () => Navigator.pop(context)
              : _confirmQuit,
        ),
      ),
      body: SafeArea(child: _buildPhase()),
    ),
  );

  Widget _buildPhase() => switch (_game.phase) {
    BombPassPhase.ticking => _buildTicking(),
    BombPassPhase.blaming => _buildBlaming(),
    BombPassPhase.result => _buildResult(),
  };

  Widget _buildTicking() {
    // Read through a *non-timekeeper* seat where possible, as a standing check
    // that this screen never needs the fuse for anything but the Timer above.
    final view = _game.viewFor(_game.players.last.id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Spacer(),
          AnimatedScale(
            scale: _pulseOn ? 1.08 : 1.0,
            duration: const Duration(milliseconds: 500),
            child: Icon(
              Icons.local_fire_department,
              size: 96,
              color: scheme.error,
            ),
          ),
          const SizedBox(height: 32),
          Text('Name a', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            view.category,
            textAlign: TextAlign.center,
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Say one and pass it. Do not be holding it when it blows.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          // No clock, no progress bar, no "about to blow" warning. Any of them
          // would let the holder stall safely, which is the whole tension gone.
          Text(
            'Nobody knows how long is left.',
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildBlaming() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          Icon(
            Icons.dangerous_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 12),
          Text(
            'BOOM',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: VotePanel(
              candidates: _game.players,
              title: 'Who was holding it?',
              confirmLabel: 'They cop it',
              onSubmit: (id) => _game.submit(BlameHolder(id)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResult() {
    final view = _game.viewFor(_game.players.first.id);
    final loser = _game.playerById(view.loserId!);
    final theme = Theme.of(context);
    final seconds = (view.revealedFuseMillis! / 1000).round();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          Text(
            '${loser.name} was holding it',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'That was a $seconds second fuse.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          Text('Points this round', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          RoundScores(
            scores: _game.roundScores,
            nameOf: (id) => _game.playerById(id).name,
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Back to games'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _playAgain,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
            ),
            child: const Text('Again'),
          ),
        ],
      ),
    );
  }

  void _playAgain() {
    _stopTimers();
    _game.removeListener(_onChanged);
    _game.dispose();
    setState(() {
      _scoresApplied = false;
      _game = _newGame(DateTime.now().microsecondsSinceEpoch & 0x7fffffff);
    });
    _startFuse();
  }

  Future<void> _confirmQuit() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Defuse it?'),
        content: const Text('The round ends. Nobody gets points.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Defuse'),
          ),
        ],
      ),
    );
    if (quit == true && mounted) Navigator.pop(context);
  }
}
