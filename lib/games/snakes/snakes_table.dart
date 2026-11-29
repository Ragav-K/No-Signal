import 'package:flutter/material.dart';

import '../../core/player.dart';
import '../../shell/widgets/hopping_token.dart';
import '../../shell/widgets/rolling_die.dart';
import 'snakes_state.dart';

const _kSide = 10;

/// Where a square sits on the ten-by-ten grid.
///
/// The board snakes: one goes bottom-left, ten is bottom-right, eleven sits
/// directly above ten, and every other row runs backwards. Getting this the
/// wrong way round puts the whole board in a mirror, so it lives in one
/// function with a test on it.
({int row, int col}) squareSpot(int square) {
  final fromBottom = (square - 1) ~/ _kSide;
  final along = (square - 1) % _kSide;
  return (
    row: _kSide - 1 - fromBottom,
    col: fromBottom.isEven ? along : _kSide - 1 - along,
  );
}

const _kTokenColours = [
  Color(0xFFE24B4A),
  Color(0xFF378ADD),
  Color(0xFF63A022),
  Color(0xFFEF9F27),
  Color(0xFFAF6FE0),
  Color(0xFF2CA58D),
];

Color tokenColour(int seat) => _kTokenColours[seat % _kTokenColours.length];

/// The squares a token visits getting from [from] to [to]: one at a time for
/// the number thrown, then a single jump if a snake or ladder carried it on.
List<int> snakesPath({required int from, required int to, int? roll}) {
  if (roll == null) return [to];
  final landed = from + roll;
  if (landed > 100) return [to];
  return [for (var n = from + 1; n <= landed; n++) n, if (landed != to) to];
}

/// The board: a hundred numbered squares, the snakes and the ladders.
class SnakesBoardPainter extends CustomPainter {
  final Color light;
  final Color dark;
  final Color ink;

  const SnakesBoardPainter({
    required this.light,
    required this.dark,
    required this.ink,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / _kSide;
    final fill = Paint()..style = PaintingStyle.fill;

    Offset centreOf(int square) {
      final spot = squareSpot(square);
      return Offset((spot.col + 0.5) * unit, (spot.row + 0.5) * unit);
    }

    // Squares, checkered so counting along a row is possible at a glance.
    for (var n = 1; n <= 100; n++) {
      final spot = squareSpot(n);
      fill.color = (spot.row + spot.col).isEven ? light : dark;
      canvas.drawRect(
        Rect.fromLTWH(spot.col * unit, spot.row * unit, unit, unit),
        fill,
      );

      final label = TextPainter(
        text: TextSpan(
          text: '$n',
          style: TextStyle(color: ink, fontSize: unit * 0.26),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
        canvas,
        Offset(spot.col * unit + unit * 0.08, spot.row * unit + unit * 0.06),
      );
    }

    // Ladders: two rails and a few rungs.
    final rail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = unit * 0.055
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF9A6B3F);

    kLadders.forEach((from, to) {
      final a = centreOf(from);
      final b = centreOf(to);
      final along = b - a;
      final length = along.distance;
      if (length == 0) return;
      final across = Offset(-along.dy, along.dx) / length * (unit * 0.16);

      canvas.drawLine(a + across, b + across, rail);
      canvas.drawLine(a - across, b - across, rail);

      final rungs = (length / (unit * 0.5)).round().clamp(2, 14);
      for (var i = 1; i < rungs; i++) {
        final t = i / rungs;
        final at = a + along * t;
        canvas.drawLine(at + across, at - across, rail);
      }
    });

    // Snakes: a tapering curve with a head on it.
    kSnakes.forEach((from, to) {
      final head = centreOf(from);
      final tail = centreOf(to);
      final along = tail - head;
      final length = along.distance;
      if (length == 0) return;
      final across = Offset(-along.dy, along.dx) / length * (unit * 0.5);

      final body = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = unit * 0.13
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF2F8F5B);

      canvas.drawPath(
        Path()
          ..moveTo(head.dx, head.dy)
          ..cubicTo(
            head.dx + across.dx,
            head.dy + across.dy,
            tail.dx - across.dx,
            tail.dy - across.dy,
            tail.dx,
            tail.dy,
          ),
        body,
      );

      fill.color = const Color(0xFF2F8F5B);
      canvas.drawCircle(head, unit * 0.15, fill);
      fill.color = Colors.white;
      canvas.drawCircle(
        head + Offset(-unit * 0.05, -unit * 0.04),
        unit * 0.035,
        fill,
      );
      canvas.drawCircle(
        head + Offset(unit * 0.05, -unit * 0.04),
        unit * 0.035,
        fill,
      );
    });
  }

  @override
  bool shouldRepaint(SnakesBoardPainter old) =>
      old.light != light || old.dark != dark || old.ink != ink;
}

/// The board with everybody's tokens on it.
class SnakesTable extends StatelessWidget {
  final SnakesView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;
  final void Function(SnakesMove move) onMove;
  final String? notice;

  const SnakesTable({
    super.key,
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
    this.notice,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        if (notice != null)
          Container(
            width: double.infinity,
            color: theme.colorScheme.errorContainer,
            padding: const EdgeInsets.all(10),
            child: Text(
              notice!,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onErrorContainer),
            ),
          ),
        _Seats(view: view, me: me, nameOf: nameOf),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(child: _board(context)),
          ),
        ),
        _Controls(view: view, me: me, nameOf: nameOf, onMove: onMove),
      ],
    );
  }

  Widget _board(BuildContext context) {
    final theme = Theme.of(context);

    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final unit = constraints.maxWidth / _kSide;

          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: SnakesBoardPainter(
                    light: theme.colorScheme.surfaceContainerHigh,
                    dark: theme.colorScheme.surfaceContainerHighest,
                    ink: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (var seat = 0; seat < view.playerOrder.length; seat++)
                _token(seat, unit),
            ],
          );
        },
      ),
    );
  }

  Widget _token(int seat, double unit) {
    final id = view.playerOrder[seat];
    final square = view.positions[id] ?? kOffBoard;

    // Fan the tokens inside a square so four on one number are all visible.
    final fan = [
      const Offset(-0.18, 0.18),
      const Offset(0.18, 0.18),
      const Offset(-0.18, -0.12),
      const Offset(0.18, -0.12),
      const Offset(0, 0.3),
      const Offset(0, -0.24),
    ][seat % 6];

    final size = unit * 0.42;

    return HoppingToken(
      key: ValueKey(id),
      position: square,
      size: size,
      // Let the die finish before the token sets off.
      delay: const Duration(milliseconds: 700),
      pathTo: (from, to) => snakesPath(
        from: from,
        to: to,
        roll: view.lastMover == id ? view.lastRoll : null,
      ),
      offsetOf: (n) {
        // Still off the board: park beside the first square.
        final spot = n == kOffBoard ? null : squareSpot(n);
        return Offset(
          ((spot?.col ?? -0.05) + 0.5 + fan.dx) * unit,
          ((spot?.row ?? 9) + 0.5 + fan.dy) * unit,
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: tokenColour(seat),
          shape: BoxShape.circle,
          border: Border.all(
            color: id == view.currentPlayer ? Colors.white : Colors.black26,
            width: id == view.currentPlayer ? 2 : 1,
          ),
        ),
      ),
    );
  }
}

class _Seats extends StatelessWidget {
  final SnakesView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;

  const _Seats({required this.view, required this.me, required this.nameOf});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        children: [
          for (var seat = 0; seat < view.playerOrder.length; seat++)
            Builder(
              builder: (context) {
                final id = view.playerOrder[seat];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: id == view.currentPlayer
                            ? tokenColour(seat)
                            : theme.colorScheme.outlineVariant,
                        width: id == view.currentPlayer ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: tokenColour(seat),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '${id == me ? "You" : nameOf(id)} · '
                          '${view.positions[id] ?? 0}',
                          style: theme.textTheme.labelMedium,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  final SnakesView view;
  final PlayerId me;
  final String Function(PlayerId) nameOf;
  final void Function(SnakesMove move) onMove;

  const _Controls({
    required this.view,
    required this.me,
    required this.nameOf,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (view.winnerId != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(
              Icons.emoji_events_outlined,
              size: 42,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 8),
            Text(
              view.winnerId == me
                  ? 'You got home first!'
                  : '${nameOf(view.winnerId!)} got home first',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      color: theme.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (view.lastRoll != null) ...[
            RollingDie(
              value: view.lastRoll,
              // SnakesView carries no roll counter to key off, unlike Ludo's
              // pendingRoll. A (mover, roll, from, to) tuple changes on
              // every real throw regardless — a player's square always
              // moves except in the rare "blocked, no move" case, and even
              // then the roll or the mover differs by the next throw.
              rollSignature: (
                view.lastMover,
                view.lastRoll,
                view.lastFrom,
                view.lastTo,
              ),
              faceColor: theme.colorScheme.surfaceContainer,
              pipColor: theme.colorScheme.onSurface,
              borderColor: theme.colorScheme.outlineVariant,
              borderWidth: 1,
              size: 48,
            ),
            const SizedBox(height: 10),
          ],
          Text(
            _story(),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              color: switch (view.lastSlide) {
                SlideKind.ladder => const Color(0xFF63A022),
                SlideKind.snake => const Color(0xFFE24B4A),
                _ => theme.colorScheme.onSurfaceVariant,
              },
            ),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: view.yourTurn ? () => onMove(Throw(me)) : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            child: Text(
              view.yourTurn
                  ? 'Throw'
                  : '${nameOf(view.currentPlayer)} is throwing',
            ),
          ),
        ],
      ),
    );
  }

  String _story() {
    final roll = view.lastRoll;
    if (roll == null) return 'First throw';

    final who = view.lastMover == me ? 'You' : nameOf(view.lastMover!);
    final verb = view.lastMover == me ? 'threw' : 'threw';

    return switch (view.lastSlide) {
      SlideKind.ladder => '$who $verb a $roll and climbed to ${view.lastTo}',
      SlideKind.snake => '$who $verb a $roll and slid down to ${view.lastTo}',
      SlideKind.blocked =>
        view.consecutiveSixes == 0 && roll == 6
            ? '$who $verb a third six and lost the turn'
            : '$who $verb a $roll — too many, no move',
      SlideKind.none => '$who $verb a $roll',
    };
  }
}
