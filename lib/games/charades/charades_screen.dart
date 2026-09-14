import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../core/game_setup.dart';
import '../../session/session_controller.dart';
import '../../shell/game_module.dart';
import '../../shell/widgets/arcade_game_chrome.dart';
import '../../shell/widgets/round_scores.dart';
import '../../theme.dart';
import 'charades_controller.dart';
import 'charades_state.dart';

/// Charades / Heads Up: phone on the forehead, tilt to score or pass.
///
/// The accelerometer lives entirely in this file. The engine only ever hears
/// [MarkCorrect] or [MarkPassed] — it has no idea a sensor exists, which is
/// why the whole game is unit-tested without a device.
class CharadesScreen extends StatefulWidget {
  final GameLaunchArgs args;

  const CharadesScreen({super.key, required this.args});

  @override
  State<CharadesScreen> createState() => _CharadesScreenState();
}

class _CharadesScreenState extends State<CharadesScreen> {
  late CharadesController _game;
  StreamSubscription<AccelerometerEvent>? _sensor;
  Timer? _clock;
  int _secondsLeft = kRoundSeconds;
  bool _scoresApplied = false;

  /// True while the phone is tilted far enough to have triggered. Blocks a
  /// second trigger until it comes back to level — without it, one tilt fires
  /// continuously at sensor rate and burns the whole deck in a second.
  bool _armed = true;

  /// Some people hold the phone the other way up, which swaps the axis sign.
  /// Rather than guess, let them flip it.
  bool _reversed = false;

  /// Brief full-screen flash after a call, so the actors know it registered
  /// without the holder needing to look.
  Color? _flash;

  static const kRoundSeconds = 60;

  /// Tilt thresholds in m/s². Gravity is 9.8, so ~6 is a decisive tip and ~3.5
  /// is comfortably back to level. The gap between them is the hysteresis that
  /// stops a wobble from double-firing.
  static const _triggerAt = 6.0;
  static const _rearmAt = 3.5;

  @override
  void initState() {
    super.initState();
    _game = _newGame(widget.args.seed);

    // This is the one game played sideways.
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  CharadesController _newGame(int seed) {
    final game = CharadesController(
      setup: GameSetup(
        players: widget.args.players,
        seed: seed,
        categoryId: widget.args.categoryId,
        difficulty: widget.args.difficulty,
      ),
    );
    game.addListener(_onChanged);
    return game;
  }

  @override
  void dispose() {
    _sensor?.cancel();
    _clock?.cancel();
    _game.removeListener(_onChanged);
    _game.dispose();
    // Hand portrait back to the rest of the app.
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    if (_game.isComplete && !_scoresApplied) {
      _scoresApplied = true;
      _stop();
      context.read<SessionController>().applyRoundScores(_game.roundScores);
    }
    setState(() {});
  }

  void _start() {
    _game.submit(const StartPlaying());

    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) {
        HapticFeedback.heavyImpact();
        _game.submit(const EndRound());
      }
    });

    _sensor = accelerometerEventStream().listen(_onTilt);
  }

  void _stop() {
    _sensor?.cancel();
    _clock?.cancel();
    _sensor = null;
    _clock = null;
  }

  /// Turn raw acceleration into at most one call per deliberate tilt.
  void _onTilt(AccelerometerEvent event) {
    if (_game.phase != CharadesPhase.playing) return;

    // In landscape the long edge of the device is the y axis, and tipping the
    // top of the phone forwards or backwards swings it through gravity.
    final tilt = _reversed ? -event.y : event.y;

    if (_armed && tilt.abs() >= _triggerAt) {
      _armed = false;
      if (tilt > 0) {
        _call(correct: true);
      } else {
        _call(correct: false);
      }
    } else if (!_armed && tilt.abs() <= _rearmAt) {
      _armed = true;
    }
  }

  void _call({required bool correct}) {
    HapticFeedback.mediumImpact();
    setState(() {
      _flash = correct ? Colors.green.shade700 : Colors.orange.shade800;
    });
    _game.submit(correct ? const MarkCorrect() : const MarkPassed());

    Timer(const Duration(milliseconds: 320), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _flash,
    body: SafeArea(child: _buildPhase()),
  );

  Widget _buildPhase() => switch (_game.phase) {
    CharadesPhase.ready => _buildReady(),
    CharadesPhase.playing => _buildPlaying(),
    CharadesPhase.result => _buildResult(),
  };

  Widget _buildReady() {
    final holder = _game.playerById(_game.holderId);
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: AppTheme.dashedPanel(fill: AppTheme.panelLight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CHARADES',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    shadows: const [
                      Shadow(color: Colors.black, offset: Offset(3, 4)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '${holder.name}, hold the phone to your forehead',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: AppTheme.ctaFill,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Screen facing out. Others act it out.\n'
                  'Tilt DOWN if they get it, UP to skip.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: AppTheme.ink.withOpacity(.82),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Tilt feels backwards',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Switch(
                      value: _reversed,
                      onChanged: (v) => setState(() => _reversed = v),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _start,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(260, 62),
                  ),
                  icon: const Icon(Icons.timer_outlined),
                  label: const Text('START 60 SECONDS'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaying() {
    // Any view will do: the word is public, because the holder is blocked from
    // reading it by where the screen is pointing, not by software.
    final view = _game.viewFor(_game.holderId);
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
      child: Stack(
        children: [
          Positioned(
            top: 12,
            left: 20,
            child: ArcadeStatusPill(
              label: '$_secondsLeft s',
              color: _secondsLeft <= 10 ? AppTheme.ctaFill : AppTheme.cyan,
              icon: Icons.timer_outlined,
            ),
          ),
          Positioned(
            top: 12,
            right: 20,
            child: ArcadeStatusPill(
              label: '${view.correctCount} got  ${view.passedCount} pass',
              color: AppTheme.lime,
              icon: Icons.emoji_events_outlined,
            ),
          ),
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 64),
              padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 26),
              decoration: AppTheme.stickerBox(
                fill: AppTheme.ink,
                borderColor: AppTheme.ctaFill,
              ),
              child: Text(
                view.currentWord,
                textAlign: TextAlign.center,
                style: theme.textTheme.displayLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                  color: _flash != null ? Colors.white : AppTheme.night,
                  height: 0.95,
                ),
              ),
            ),
          ),
          // Tapping works too. The tilt is the fun way, but a phone with a flaky
          // sensor shouldn't make the game unplayable.
          Positioned(
            left: 24,
            right: 24,
            bottom: 18,
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _call(correct: false),
                    child: const Text('SKIP'),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _call(correct: true),
                    child: const Text('GOT IT'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResult() {
    final view = _game.viewFor(_game.holderId);
    final holder = _game.playerById(_game.holderId);
    final theme = Theme.of(context);

    return DecoratedBox(
      decoration: BoxDecoration(gradient: AppTheme.screenGradient()),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Text(
              '${holder.name} got ${view.correctCount}',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            for (final call in view.calls!)
              ListTile(
                dense: true,
                leading: Icon(
                  call.correct
                      ? Icons.check_circle
                      : Icons.remove_circle_outline,
                  color: call.correct
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
                title: Text(call.word),
              ),
            const SizedBox(height: 16),
            Text('Points this round', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            RoundScores(
              scores: _game.roundScores,
              nameOf: (id) => _game.playerById(id).name,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              child: const Text('Back to games'),
            ),
          ],
        ),
      ),
    );
  }
}
