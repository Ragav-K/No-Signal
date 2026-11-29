import 'package:flutter/material.dart';

import '../../shell/widgets/hopping_token.dart';
import 'ludo_state.dart';

/// A square on the 15×15 board.
///
/// Dart note: a record typedef. `(int, int)` is a positional record — a tuple
/// with no class to declare — and naming the fields makes `cell.row` work.
typedef Cell = ({int row, int col});

Cell _c(int row, int col) => (row: row, col: col);

/// The board is fifteen squares across, which is what makes the cross fit:
/// six for each yard, three for the arm between them.
const kGrid = 15;

/// The fifty-two shared squares, in playing order, starting at red's entry.
///
/// Walking the ring clockwise: out along the left arm, up the left side of the
/// top arm, across its head, down the right side, and so on round. Index 0 is
/// red's start, 13 green's, 26 yellow's, 39 blue's — which is why the four
/// entry cells come out thirteen apart in [LudoColourInfo.entryCell] without
/// anybody having to arrange it.
final List<Cell> kRingPath = [
  // Left arm, heading in.
  for (var col = 1; col <= 5; col++) _c(6, col),
  // Up the left side of the top arm.
  for (var row = 5; row >= 0; row--) _c(row, 6),
  _c(0, 7),
  _c(0, 8),
  // Down the right side of the top arm.
  for (var row = 1; row <= 5; row++) _c(row, 8),
  // Out along the right arm.
  for (var col = 9; col <= 14; col++) _c(6, col),
  _c(7, 14),
  _c(8, 14),
  // Back in along the bottom of the right arm.
  for (var col = 13; col >= 9; col--) _c(8, col),
  // Down the right side of the bottom arm.
  for (var row = 9; row <= 14; row++) _c(row, 8),
  _c(14, 7),
  _c(14, 6),
  // Up the left side of the bottom arm.
  for (var row = 13; row >= 9; row--) _c(row, 6),
  // Back in along the bottom of the left arm.
  for (var col = 5; col >= 0; col--) _c(8, col),
  _c(7, 0),
  _c(6, 0),
];

/// The five visible squares of each colour's home column.
///
/// The sixth and last step — [kFinish] — is the middle of the board, drawn
/// separately.
const Map<LudoColour, List<Cell>> kHomeColumns = {
  LudoColour.red: [
    (row: 7, col: 1),
    (row: 7, col: 2),
    (row: 7, col: 3),
    (row: 7, col: 4),
    (row: 7, col: 5),
  ],
  LudoColour.green: [
    (row: 1, col: 7),
    (row: 2, col: 7),
    (row: 3, col: 7),
    (row: 4, col: 7),
    (row: 5, col: 7),
  ],
  LudoColour.yellow: [
    (row: 7, col: 13),
    (row: 7, col: 12),
    (row: 7, col: 11),
    (row: 7, col: 10),
    (row: 7, col: 9),
  ],
  LudoColour.blue: [
    (row: 13, col: 7),
    (row: 12, col: 7),
    (row: 11, col: 7),
    (row: 10, col: 7),
    (row: 9, col: 7),
  ],
};

/// Top-left corner of each colour's 6×6 yard.
const Map<LudoColour, Cell> kYardOrigin = {
  LudoColour.red: (row: 0, col: 0),
  LudoColour.green: (row: 0, col: 9),
  LudoColour.yellow: (row: 9, col: 9),
  LudoColour.blue: (row: 9, col: 0),
};

/// Where the four tokens sit inside a yard, relative to its corner.
const List<({double row, double col})> kYardSlots = [
  (row: 1.5, col: 1.5),
  (row: 1.5, col: 3.5),
  (row: 3.5, col: 1.5),
  (row: 3.5, col: 3.5),
];

Color colourOf(LudoColour c) => switch (c) {
  LudoColour.red => const Color(0xFFE24B4A),
  LudoColour.green => const Color(0xFF63A022),
  LudoColour.yellow => const Color(0xFFEF9F27),
  LudoColour.blue => const Color(0xFF378ADD),
};

/// Where a token sits, in grid coordinates, possibly between squares.
///
/// Returns fractional row and column so a token in a yard slot or nudged aside
/// to share a square lands where it should.
({double row, double col}) tokenSpot({
  required LudoColour colour,
  required int progress,
  required int tokenIndex,
}) {
  if (progress == kInYard) {
    final origin = kYardOrigin[colour]!;
    final slot = kYardSlots[tokenIndex];
    return (row: origin.row + slot.row, col: origin.col + slot.col);
  }

  if (progress == kFinish) {
    // Home. Fan the four out a little so they do not sit on top of each other
    // in the middle of the board.
    const centre = 7.0;
    final fan = [
      (r: -0.35, c: 0.0),
      (r: 0.0, c: 0.35),
      (r: 0.35, c: 0.0),
      (r: 0.0, c: -0.35),
    ][tokenIndex];
    return (row: centre + fan.r, col: centre + fan.c);
  }

  if (progress >= kRingSteps) {
    final cell = kHomeColumns[colour]![progress - kRingSteps];
    return (row: cell.row.toDouble(), col: cell.col.toDouble());
  }

  final cell = kRingPath[(colour.entryCell + progress) % kRingCells];
  return (row: cell.row.toDouble(), col: cell.col.toDouble());
}

/// The board itself: squares, arms, yards, stars and the middle.
///
/// Painted rather than built out of widgets. Two hundred and twenty-five cells
/// as `Container`s would be two hundred and twenty-five render objects rebuilt
/// on every dice roll; this is one.
class LudoBoardPainter extends CustomPainter {
  final Color line;
  final Color square;

  const LudoBoardPainter({required this.line, required this.square});

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / kGrid;
    final fill = Paint()..style = PaintingStyle.fill;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = line;

    Rect cellRect(num row, num col, [num w = 1, num h = 1]) =>
        Rect.fromLTWH(col * unit, row * unit, w * unit, h * unit);

    // The whole playing surface.
    fill.color = square;
    canvas.drawRect(Offset.zero & size, fill);

    // Yards: a big block of colour with a lighter well in the middle.
    for (final entry in kYardOrigin.entries) {
      final origin = entry.value;
      fill.color = colourOf(entry.key);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          cellRect(origin.row, origin.col, 6, 6).deflate(unit * 0.15),
          Radius.circular(unit * 0.6),
        ),
        fill,
      );
      fill.color = square;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          cellRect(origin.row + 1, origin.col + 1, 4, 4),
          Radius.circular(unit * 0.4),
        ),
        fill,
      );
    }

    // Home columns, in their own colour.
    for (final entry in kHomeColumns.entries) {
      fill.color = colourOf(entry.key).withValues(alpha: 0.85);
      for (final cell in entry.value) {
        canvas.drawRect(cellRect(cell.row, cell.col), fill);
      }
    }

    // Entry squares wear their colour too, so you can see where you come out.
    for (final colour in LudoColour.values) {
      final cell = kRingPath[colour.entryCell];
      fill.color = colourOf(colour).withValues(alpha: 0.55);
      canvas.drawRect(cellRect(cell.row, cell.col), fill);
    }

    // The grid, over the arms only — the yards are solid blocks.
    for (final cell in kRingPath) {
      canvas.drawRect(cellRect(cell.row, cell.col), stroke);
    }
    for (final cells in kHomeColumns.values) {
      for (final cell in cells) {
        canvas.drawRect(cellRect(cell.row, cell.col), stroke);
      }
    }

    // Stars on the safe squares.
    fill.color = line;
    for (final index in kSafeCells) {
      final cell = kRingPath[index];
      _star(
        canvas,
        Offset((cell.col + 0.5) * unit, (cell.row + 0.5) * unit),
        unit * 0.3,
        fill,
      );
    }

    // The middle: four triangles pointing in, one per colour.
    final centre = Offset(7.5 * unit, 7.5 * unit);
    final corners = [
      Offset(6 * unit, 6 * unit),
      Offset(9 * unit, 6 * unit),
      Offset(9 * unit, 9 * unit),
      Offset(6 * unit, 9 * unit),
    ];
    // Triangle i sits on the side its colour arrives from.
    const facing = [
      LudoColour.green,
      LudoColour.yellow,
      LudoColour.blue,
      LudoColour.red,
    ];
    for (var i = 0; i < 4; i++) {
      fill.color = colourOf(facing[i]);
      canvas.drawPath(
        Path()
          ..moveTo(corners[i].dx, corners[i].dy)
          ..lineTo(corners[(i + 1) % 4].dx, corners[(i + 1) % 4].dy)
          ..lineTo(centre.dx, centre.dy)
          ..close(),
        fill,
      );
    }
  }

  void _star(Canvas canvas, Offset at, double r, Paint paint) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? r : r * 0.45;
      final angle = -1.5708 + i * 0.6283;
      final point = Offset(
        at.dx + radius * _cos(angle),
        at.dy + radius * _sin(angle),
      );
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  // Small local trig so the file does not import dart:math for two calls.
  double _cos(double a) => _sin(a + 1.5708);
  double _sin(double a) {
    // Bhaskara's approximation is plenty for a ten-point star.
    var x = a % 6.2832;
    if (x < 0) x += 6.2832;
    final negate = x > 3.1416;
    if (negate) x -= 3.1416;
    final v = (16 * x * (3.1416 - x)) / (49.348 - 4 * x * (3.1416 - x));
    return negate ? -v : v;
  }

  @override
  bool shouldRepaint(LudoBoardPainter old) =>
      old.line != line || old.square != square;
}

/// The board with everybody's tokens on it.
///
/// Tokens are real widgets rather than paint, because they need to be tapped
/// and because a token that can be tapped should look like it can.
class LudoBoard extends StatelessWidget {
  final LudoView view;
  final void Function(int tokenIndex) onTapToken;

  const LudoBoard({super.key, required this.view, required this.onTapToken});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = view.playerOrder.firstWhere(
      (id) => view.colours[id] == view.yourColour,
    );
    final legal = view.yourLegalMoves.toSet();

    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final unit = constraints.maxWidth / kGrid;

          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: LudoBoardPainter(
                    line: theme.colorScheme.outlineVariant,
                    square: theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
              ),
              for (final id in view.playerOrder)
                for (var i = 0; i < view.tokens[id]!.length; i++)
                  _token(
                    context: context,
                    unit: unit,
                    colour: view.colours[id]!,
                    progress: view.tokens[id]![i],
                    tokenIndex: i,
                    // Only your own tokens are ever tappable, and only the
                    // ones the engine says can move.
                    tappable: id == me && legal.contains(i),
                  ),
            ],
          );
        },
      ),
    );
  }

  Widget _token({
    required BuildContext context,
    required double unit,
    required LudoColour colour,
    required int progress,
    required int tokenIndex,
    required bool tappable,
  }) {
    final size = unit * 0.78;

    return HoppingToken(
      key: ValueKey((colour, tokenIndex)),
      position: progress,
      size: size,
      // Walk square by square. A captured token goes straight back home.
      pathTo: (from, to) => from != kInYard && to > from
          ? [for (var p = from + 1; p <= to; p++) p]
          : [to],
      offsetOf: (p) {
        final spot = tokenSpot(
          colour: colour,
          progress: p,
          tokenIndex: tokenIndex,
        );
        return Offset((spot.col + 0.5) * unit, (spot.row + 0.5) * unit);
      },
      child: GestureDetector(
        onTap: tappable ? () => onTapToken(tokenIndex) : null,
        child: Container(
          decoration: BoxDecoration(
            color: colourOf(colour),
            shape: BoxShape.circle,
            border: Border.all(
              // A ring round the ones you can move. Without it, working out
              // what is tappable means re-deriving the rules in your head.
              color: tappable
                  ? Colors.white
                  : Colors.black.withValues(alpha: 0.35),
              width: tappable ? 2.5 : 1,
            ),
          ),
        ),
      ),
    );
  }
}
