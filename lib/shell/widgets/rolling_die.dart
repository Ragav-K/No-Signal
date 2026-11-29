import 'dart:math';

import 'package:flutter/material.dart';

/// A die face that tumbles before it settles, instead of snapping straight
/// to its result.
///
/// Used by every game with a real die: Ludo, Snakes and Ladders, Yahtzee.
/// One widget rather than three copies of the same pip grid, so a change to
/// how a roll *feels* only has to be made once.
///
/// The face shown mid-roll is invented locally, purely for show — nothing
/// about *what* the die lands on is decided here. [value] is always the
/// true, engine-decided result (from [LudoEngine.diceFor],
/// [SnakesEngine.diceFor] or the Yahtzee equivalent), derived from the
/// round's seed and a counter held in state. This widget never gets to pick
/// a number; it only gets to stall briefly before showing the one it was
/// given. That split matters — see the games' engines for why the number
/// itself can never come from the client.
class RollingDie extends StatefulWidget {
  /// The true face. `null` means "no roll yet" and shows an empty die.
  final int? value;

  /// Anything that changes identity exactly when a new roll happens.
  ///
  /// Comparing [value] alone isn't enough — rolling a four twice in a row is
  /// completely ordinary and must still tumble the second time. Each call
  /// site picks something that is guaranteed to change on every real roll:
  /// Ludo's `pendingRoll` passes through `null` between every roll, so it
  /// doubles as its own signature; Snakes has no such counter exposed on its
  /// view, so the call site combines mover, roll and from/to into one key;
  /// Yahtzee passes a held-or-not marker per die so kept dice never spin.
  final Object? rollSignature;

  final Color faceColor;
  final Color pipColor;
  final Color? borderColor;
  final double borderWidth;
  final double size;

  const RollingDie({
    super.key,
    required this.value,
    required this.rollSignature,
    required this.faceColor,
    required this.pipColor,
    this.borderColor,
    this.borderWidth = 0,
    this.size = 54,
  });

  @override
  State<RollingDie> createState() => _RollingDieState();
}

class _RollingDieState extends State<RollingDie>
    with SingleTickerProviderStateMixin {
  // Keep the visual roll aligned with the gameplay handoff. The surrounding
  // game screens allow 700 ms before the settled face is read or acted on.
  static const Duration _rollDuration = Duration(milliseconds: 700);

  static const Map<int, List<int>> _pips = {
    1: [4],
    2: [0, 8],
    3: [0, 4, 8],
    4: [0, 2, 6, 8],
    5: [0, 2, 4, 6, 8],
    6: [0, 2, 3, 5, 6, 8],
  };

  late final AnimationController _controller;
  late final Animation<double> _toss;
  late final Animation<double> _settle;
  late final Animation<double> _shadow;
  final _random = Random();

  int? _shownValue;
  int _lastTumbleStep = -1;
  Object? _seenSignature;

  @override
  void initState() {
    super.initState();
    _seenSignature = widget.rollSignature;
    _shownValue = widget.value;
    _controller = AnimationController(vsync: this, duration: _rollDuration)
      ..addListener(_onTick);
    _toss = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.74, curve: Curves.easeOutCubic),
    );
    _settle = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.62, 1, curve: Curves.elasticOut),
    );
    _shadow = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0, 0.9, curve: Curves.easeInOutCubic),
    );
  }

  void _onTick() {
    // Settle onto the real face for the last quarter of the animation, so it
    // reads as the die coming to rest rather than freezing mid-tumble.
    if (_controller.value > 0.76) {
      if (_shownValue != widget.value) {
        setState(() => _shownValue = widget.value);
      }
      return;
    }
    // Start frantic, then slow down as the die settles.
    final step = (_controller.value * (16 - (_controller.value * 5))).floor();
    if (step != _lastTumbleStep) {
      _lastTumbleStep = step;
      setState(() => _shownValue = 1 + _random.nextInt(6));
    }
  }

  @override
  void didUpdateWidget(RollingDie oldWidget) {
    super.didUpdateWidget(oldWidget);

    final isNewRoll =
        widget.rollSignature != _seenSignature && widget.value != null;
    _seenSignature = widget.rollSignature;

    if (!isNewRoll) {
      // Not a new roll — e.g. a rebuild for an unrelated reason. Keep
      // showing the true value once nothing is mid-tumble.
      if (!_controller.isAnimating) {
        _shownValue = widget.value;
      }
      return;
    }

    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      setState(() => _shownValue = widget.value);
    } else {
      _lastTumbleStep = -1;
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = _pips[_shownValue] ?? const <int>[];

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final spinning = _controller.isAnimating;
        final t = _controller.value;
        final tumble = spinning ? (1 - _toss.value) : 0.0;
        final hop = spinning ? sin(t * pi) : 0.0;
        final settleKick = spinning ? sin(_settle.value * pi) : 0.0;
        final angle = spinning
            ? (sin(t * pi * 5.4) * 0.35 * tumble) + (settleKick * 0.05)
            : 0.0;
        final tiltX = spinning ? sin(t * pi * 4.2) * 0.48 * tumble : 0.0;
        final tiltY = spinning ? cos(t * pi * 3.6) * 0.42 * tumble : 0.0;
        final scale = spinning
            ? 1 + (hop * 0.2) - (settleKick.abs() * 0.025)
            : 1.0;
        final y = spinning ? -widget.size * 0.16 * hop : 0.0;
        final shadowOpacity = spinning
            ? 0.14 + (0.2 * (1 - _shadow.value)) + (0.08 * hop)
            : 0.18;
        final shadowBlur = spinning ? 18 + (16 * hop) : 12.0;
        final transform = Matrix4.identity()
          ..setEntry(3, 2, 0.0018)
          ..translate(0.0, y)
          ..rotateX(tiltX)
          ..rotateY(tiltY)
          ..rotateZ(angle)
          ..scale(scale);

        return DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(shadowOpacity),
                blurRadius: shadowBlur,
                offset: Offset(0, spinning ? 10 + (8 * hop) : 7),
              ),
            ],
          ),
          child: Transform(
            alignment: Alignment.center,
            transform: transform,
            child: child,
          ),
        );
      },
      child: Container(
        width: widget.size,
        height: widget.size,
        padding: EdgeInsets.all(widget.size * 0.15),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(widget.faceColor, Colors.white, 0.18)!,
              widget.faceColor,
              Color.lerp(widget.faceColor, Colors.black, 0.18)!,
            ],
          ),
          borderRadius: BorderRadius.circular(widget.size * 0.22),
          border: widget.borderWidth > 0
              ? Border.all(
                  color: widget.borderColor ?? Colors.transparent,
                  width: widget.borderWidth,
                )
              : null,
        ),
        child: GridView.count(
          crossAxisCount: 3,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < 9; i++)
              Center(
                child: on.contains(i)
                    ? Container(
                        width: widget.size * 0.13,
                        height: widget.size * 0.13,
                        decoration: BoxDecoration(
                          color: widget.pipColor,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.24),
                              blurRadius: widget.size * 0.035,
                              offset: Offset(0, widget.size * 0.018),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }
}
