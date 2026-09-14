import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/games/ludo/ludo_board.dart';
import 'package:no_signal/games/ludo/ludo_state.dart';

/// The board layout, checked by arithmetic rather than by eye.
///
/// Fifty-two squares wrapped round a fifteen-by-fifteen grid is the kind of
/// thing that looks right at a glance and is wrong by one square in the
/// bottom-left corner. Nobody notices until a token walks off the edge of the
/// board mid-game, so none of it is left to looking.
void main() {
  group('the ring', () {
    test('is exactly fifty-two squares', () {
      expect(kRingPath, hasLength(kRingCells));
    });

    test('never visits the same square twice', () {
      final seen = <String>{};
      for (final cell in kRingPath) {
        expect(
          seen.add('${cell.row},${cell.col}'),
          isTrue,
          reason: 'square ${cell.row},${cell.col} appears twice',
        );
      }
    });

    test('stays on the board', () {
      for (final cell in kRingPath) {
        expect(cell.row, inInclusiveRange(0, kGrid - 1));
        expect(cell.col, inInclusiveRange(0, kGrid - 1));
      }
    });

    test('is a closed loop, turning exactly four corners', () {
      // Consecutive squares touch, except at the four inside corners of the
      // cross, where the track rounds the centre block and the two squares
      // meet only at a point. That is how a printed board works — but there
      // must be exactly four of them, and nothing may ever be further apart.
      var corners = 0;
      for (var i = 0; i < kRingPath.length; i++) {
        final a = kRingPath[i];
        final b = kRingPath[(i + 1) % kRingPath.length];
        final distance = (a.row - b.row).abs() + (a.col - b.col).abs();
        expect(
          distance,
          lessThanOrEqualTo(2),
          reason: 'step $i → ${(i + 1) % kRingPath.length} jumps too far',
        );
        if (distance == 2) corners++;
      }
      expect(corners, 4, reason: 'the track does not go round the middle');
    });

    test('stays inside the cross, never in a yard', () {
      // A ring square must have row or column in the 6–8 band; anything else
      // is inside somebody's yard.
      for (final cell in kRingPath) {
        final inArm =
            (cell.row >= 6 && cell.row <= 8) ||
            (cell.col >= 6 && cell.col <= 8);
        expect(inArm, isTrue, reason: '${cell.row},${cell.col} is in a yard');
      }
    });

    test('never runs down the middle lane', () {
      // Row 7 and column 7 are home columns. The shared ring must not touch
      // them, or one colour would walk up another colour's run.
      for (final cell in kRingPath) {
        final middle = cell.row == 7 && cell.col == 7;
        expect(middle, isFalse);
        if (cell.row == 7) {
          expect(
            cell.col == 0 || cell.col == 14,
            isTrue,
            reason: 'ring square ${cell.row},${cell.col} is in a home column',
          );
        }
        if (cell.col == 7) {
          expect(
            cell.row == 0 || cell.row == 14,
            isTrue,
            reason: 'ring square ${cell.row},${cell.col} is in a home column',
          );
        }
      }
    });
  });

  group('the four sides', () {
    test('start thirteen apart', () {
      final entries = LudoColour.values.map((c) => c.entryCell).toList();
      expect(entries, [0, 13, 26, 39]);
    });

    test('each entry square is on its own arm', () {
      expect(kRingPath[0], (row: 6, col: 1));
      expect(kRingPath[13], (row: 1, col: 8));
      expect(kRingPath[26], (row: 8, col: 13));
      expect(kRingPath[39], (row: 13, col: 6));
    });

    test('each entry square touches its own yard', () {
      for (final colour in LudoColour.values) {
        final entry = kRingPath[colour.entryCell];
        final yard = kYardOrigin[colour]!;

        // The entry square must sit directly against the 6×6 yard block, or a
        // token would appear on the far side of the board when it came out.
        final touchesRows =
            entry.row >= yard.row - 1 && entry.row <= yard.row + 6;
        final touchesCols =
            entry.col >= yard.col - 1 && entry.col <= yard.col + 6;
        expect(
          touchesRows && touchesCols,
          isTrue,
          reason: '${colour.label} comes out nowhere near its yard',
        );
      }
    });

    test('the four yards do not overlap each other or the cross', () {
      final claimed = <String>{};
      for (final origin in kYardOrigin.values) {
        for (var r = origin.row; r < origin.row + 6; r++) {
          for (var c = origin.col; c < origin.col + 6; c++) {
            expect(claimed.add('$r,$c'), isTrue, reason: 'yards overlap');
            final inArm = (r >= 6 && r <= 8) || (c >= 6 && c <= 8);
            expect(inArm, isFalse, reason: 'yard square $r,$c is on the track');
          }
        }
      }
      expect(claimed, hasLength(4 * 36));
    });
  });

  group('the safe squares', () {
    test('there are eight of them', () {
      expect(kSafeCells, hasLength(8));
    });

    test('four are the entry squares and four are between', () {
      for (final colour in LudoColour.values) {
        expect(
          kSafeCells.contains(colour.entryCell),
          isTrue,
          reason: '${colour.label} cannot be knocked off as it comes out',
        );
      }
      // The stars sit eight along from each entry, so every side has one
      // within reach and none of them is closer to one colour than another.
      for (final colour in LudoColour.values) {
        expect(kSafeCells.contains(colour.entryCell + 8), isTrue);
      }
    });

    test('every one is a real square on the ring', () {
      for (final index in kSafeCells) {
        expect(index, inInclusiveRange(0, kRingCells - 1));
      }
    });
  });

  group('home columns', () {
    test('each has five visible squares', () {
      for (final entry in kHomeColumns.entries) {
        expect(entry.value, hasLength(kHomeSteps - 1));
      }
    });

    test('each runs inward towards the middle', () {
      for (final entry in kHomeColumns.entries) {
        final cells = entry.value;
        // The last one is the square nearest the centre, so a token walking up
        // its column gets closer to the middle with every step.
        double distance(Cell c) =>
            ((c.row - 7).abs() + (c.col - 7).abs()).toDouble();
        for (var i = 1; i < cells.length; i++) {
          expect(
            distance(cells[i]) < distance(cells[i - 1]),
            isTrue,
            reason: '${entry.key.label} home column doubles back',
          );
        }
      }
    });

    test('no two colours share a home square', () {
      final seen = <String>{};
      for (final cells in kHomeColumns.values) {
        for (final c in cells) {
          expect(seen.add('${c.row},${c.col}'), isTrue);
        }
      }
      expect(seen, hasLength(4 * (kHomeSteps - 1)));
    });

    test('no home square is also a ring square', () {
      final ring = {for (final c in kRingPath) '${c.row},${c.col}'};
      for (final cells in kHomeColumns.values) {
        for (final c in cells) {
          expect(
            ring.contains('${c.row},${c.col}'),
            isFalse,
            reason: '${c.row},${c.col} is both track and home',
          );
        }
      }
    });
  });

  group('placing a token', () {
    test('every position a token can hold lands on the board', () {
      // Yard, all fifty-two ring steps, the home column and the finish — for
      // all four colours and all four tokens. If any of them is off the grid,
      // a token vanishes mid-game.
      for (final colour in LudoColour.values) {
        for (var token = 0; token < 4; token++) {
          for (var progress = kInYard; progress <= kFinish; progress++) {
            final spot = tokenSpot(
              colour: colour,
              progress: progress,
              tokenIndex: token,
            );
            expect(
              spot.row >= 0 && spot.row <= kGrid,
              isTrue,
              reason: '${colour.label} token $token at $progress is off-board',
            );
            expect(spot.col >= 0 && spot.col <= kGrid, isTrue);
          }
        }
      }
    });

    test('a token in the yard sits inside its own yard', () {
      for (final colour in LudoColour.values) {
        final yard = kYardOrigin[colour]!;
        for (var token = 0; token < 4; token++) {
          final spot = tokenSpot(
            colour: colour,
            progress: kInYard,
            tokenIndex: token,
          );
          expect(spot.row, inInclusiveRange(yard.row + 1, yard.row + 5));
          expect(spot.col, inInclusiveRange(yard.col + 1, yard.col + 5));
        }
      }
    });

    test('the four yard slots are four different places', () {
      for (final colour in LudoColour.values) {
        final spots = {
          for (var t = 0; t < 4; t++)
            '${tokenSpot(colour: colour, progress: kInYard, tokenIndex: t)}',
        };
        expect(spots, hasLength(4));
      }
    });

    test('a token never jumps more than a corner, all the way round', () {
      for (final colour in LudoColour.values) {
        for (var p = 0; p < kRingSteps - 1; p++) {
          final a = tokenSpot(colour: colour, progress: p, tokenIndex: 0);
          final b = tokenSpot(colour: colour, progress: p + 1, tokenIndex: 0);
          final distance = (a.row - b.row).abs() + (a.col - b.col).abs();
          expect(
            distance,
            lessThanOrEqualTo(2),
            reason: '${colour.label} jumps between $p and ${p + 1}',
          );
        }
      }
    });

    test('every colour turns into its own home column from next door', () {
      // The one that catches an off-by-one in the ring length. Get [kRingSteps]
      // wrong and each colour sails one square past its own turning, then
      // appears in its home column from a diagonal.
      for (final colour in LudoColour.values) {
        final lastRing = tokenSpot(
          colour: colour,
          progress: kRingSteps - 1,
          tokenIndex: 0,
        );
        final firstHome = kHomeColumns[colour]!.first;
        final distance =
            (lastRing.row - firstHome.row).abs() +
            (lastRing.col - firstHome.col).abs();
        expect(
          distance,
          1,
          reason:
              '${colour.label} turns home from '
              '${lastRing.row},${lastRing.col} into '
              '${firstHome.row},${firstHome.col}',
        );
      }
    });

    test('the step into the home column is a single square too', () {
      for (final colour in LudoColour.values) {
        final last = tokenSpot(
          colour: colour,
          progress: kRingSteps - 1,
          tokenIndex: 0,
        );
        final first = tokenSpot(
          colour: colour,
          progress: kRingSteps,
          tokenIndex: 0,
        );
        final distance =
            (last.row - first.row).abs() + (last.col - first.col).abs();
        expect(
          distance,
          1,
          reason: '${colour.label} teleports into its home column',
        );
      }
    });

    test('two colours on the same ring square land on the same spot', () {
      // Red at 18 and green at 5 are both on ring square 18 — the capture the
      // engine test relies on. The board has to agree, or a capture would
      // happen between two tokens that look nowhere near each other.
      final red = tokenSpot(
        colour: LudoColour.red,
        progress: 18,
        tokenIndex: 0,
      );
      final green = tokenSpot(
        colour: LudoColour.green,
        progress: 5,
        tokenIndex: 0,
      );
      expect(red, green);
    });

    test('finished tokens gather in the middle without stacking', () {
      final spots = <String>{};
      for (var t = 0; t < 4; t++) {
        final spot = tokenSpot(
          colour: LudoColour.blue,
          progress: kFinish,
          tokenIndex: t,
        );
        // Inside the centre block.
        expect(spot.row, inInclusiveRange(6.0, 9.0));
        expect(spot.col, inInclusiveRange(6.0, 9.0));
        spots.add('$spot');
      }
      expect(
        spots,
        hasLength(4),
        reason: 'finished tokens sit on top of each other',
      );
    });
  });
}
