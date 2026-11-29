import 'package:flutter/material.dart';

/// A board token that travels along its path one square at a time, with a
/// small hop on each, instead of cutting straight across the board.
///
/// Must sit directly inside a [Stack].
class HoppingToken extends StatefulWidget {
  /// The square the token is on, in whatever numbering the game uses.
  final int position;

  /// Every square to visit going from one position to another, ending at `to`.
  final List<int> Function(int from, int to) pathTo;

  /// Centre of a square, in the stack's coordinates.
  final Offset Function(int position) offsetOf;

  final double size;
  final Duration delay;
  final Widget child;

  const HoppingToken({
    super.key,
    required this.position,
    required this.pathTo,
    required this.offsetOf,
    required this.size,
    required this.child,
    this.delay = Duration.zero,
  });

  static const stepDuration = Duration(milliseconds: 150);

  @override
  State<HoppingToken> createState() => _HoppingTokenState();
}

class _HoppingTokenState extends State<HoppingToken>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// Squares of the current journey, starting where it set off from.
  List<int> _path = const [];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didUpdateWidget(HoppingToken old) {
    super.didUpdateWidget(old);
    if (widget.position == old.position) return;

    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _controller.stop();
      return;
    }
    _path = [old.position, ...widget.pathTo(old.position, widget.position)];
    _controller
      ..duration = widget.delay + HoppingToken.stepDuration * (_path.length - 1)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    child: widget.child,
    builder: (context, child) {
      var centre = widget.offsetOf(widget.position);
      if (_controller.isAnimating) {
        final elapsed =
            _controller.duration! * _controller.value - widget.delay;
        final steps =
            (elapsed.inMicroseconds / HoppingToken.stepDuration.inMicroseconds)
                .clamp(0.0, _path.length - 1.0);
        final index = steps.floor().clamp(0, _path.length - 2);
        final t = steps - index;
        centre = Offset.lerp(
          widget.offsetOf(_path[index]),
          widget.offsetOf(_path[index + 1]),
          t,
        )!.translate(0, -widget.size * 0.4 * 4 * t * (1 - t));
      }
      return Positioned(
        left: centre.dx - widget.size / 2,
        top: centre.dy - widget.size / 2,
        width: widget.size,
        height: widget.size,
        child: child!,
      );
    },
  );
}
