import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme.dart';

class RoundTimer extends StatefulWidget {
  final Duration duration;
  final VoidCallback? onComplete;
  final bool autoStart;
  final bool showControls;

  const RoundTimer({
    super.key,
    required this.duration,
    this.onComplete,
    this.autoStart = true,
    this.showControls = true,
  });

  @override
  State<RoundTimer> createState() => _RoundTimerState();
}

class _RoundTimerState extends State<RoundTimer> {
  late Duration _remaining = widget.duration;
  Timer? _ticker;
  bool _running = false;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) _start();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _start() {
    if (_running || _remaining <= Duration.zero) return;
    setState(() => _running = true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _remaining -= const Duration(seconds: 1);
        if (_remaining <= Duration.zero) {
          _remaining = Duration.zero;
          _running = false;
          _ticker?.cancel();
        }
      });
      if (_remaining == Duration.zero && !_fired) {
        _fired = true;
        widget.onComplete?.call();
      }
    });
  }

  void _pause() {
    _ticker?.cancel();
    setState(() => _running = false);
  }

  void _reset() {
    _ticker?.cancel();
    setState(() {
      _remaining = widget.duration;
      _running = false;
      _fired = false;
    });
  }

  void _addTime() {
    setState(() {
      _remaining += const Duration(seconds: 30);
      _fired = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = widget.duration.inSeconds;
    final left = _remaining.inSeconds;
    final progress = total == 0 ? 0.0 : left / total;
    final urgent = left <= 10 && left > 0;
    final minutes = left ~/ 60;
    final seconds = left % 60;
    final label = '$minutes:${seconds.toString().padLeft(2, '0')}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: AppTheme.panel.withOpacity(.92),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: urgent ? AppTheme.ctaFill : AppTheme.ink.withOpacity(.3),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(.42),
                offset: const Offset(3, 4),
                blurRadius: 0,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 34,
                height: 34,
                child: CircularProgressIndicator(
                  value: 1 - progress,
                  strokeWidth: 4,
                  backgroundColor: AppTheme.panelLight,
                  valueColor: AlwaysStoppedAnimation(
                    urgent ? AppTheme.ctaFill : AppTheme.cyan,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                label,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: urgent ? AppTheme.ctaFill : AppTheme.ink,
                  shadows: const [
                    Shadow(color: Colors.black, offset: Offset(2, 2)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (widget.showControls) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                onPressed: _running ? _pause : _start,
                icon: Icon(_running ? Icons.pause : Icons.play_arrow),
                tooltip: _running ? 'Pause' : 'Start',
              ),
              const SizedBox(width: 12),
              TextButton.icon(
                onPressed: _addTime,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('30s'),
              ),
              const SizedBox(width: 12),
              IconButton.filledTonal(
                onPressed: _reset,
                icon: const Icon(Icons.refresh),
                tooltip: 'Reset',
              ),
            ],
          ),
        ],
      ],
    );
  }
}
