import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/games/snakes/snakes_state.dart';
import 'package:no_signal/games/snakes/snakes_table.dart';

/// The board snakes back and forth, and getting that backwards puts every
/// ladder in a mirror. Cheap to check, impossible to see without a screen.
void main() {
  group('the serpentine', () {
    test('one is bottom left and ten is bottom right', () {
      expect(squareSpot(1), (row: 9, col: 0));
      expect(squareSpot(10), (row: 9, col: 9));
    });

    test('eleven sits directly above ten', () {
      expect(squareSpot(11), (row: 8, col: 9));
    });

    test('the second row runs backwards', () {
      expect(squareSpot(12), (row: 8, col: 8));
      expect(squareSpot(20), (row: 8, col: 0));
    });

    test('twenty-one sits directly above twenty', () {
      expect(squareSpot(21), (row: 7, col: 0));
    });

    test('a hundred is top left', () {
      // Ten rows up, and the tenth row runs backwards, so the last square is
      // on the left rather than the right.
      expect(squareSpot(100), (row: 0, col: 0));
      expect(squareSpot(91), (row: 0, col: 9));
    });

    test('every square gets its own place on the grid', () {
      final seen = <String>{};
      for (var n = 1; n <= kLastSquare; n++) {
        final spot = squareSpot(n);
        expect(spot.row, inInclusiveRange(0, 9));
        expect(spot.col, inInclusiveRange(0, 9));
        expect(
          seen.add('${spot.row},${spot.col}'),
          isTrue,
          reason: 'square $n',
        );
      }
      expect(seen, hasLength(kLastSquare));
    });

    test('consecutive squares are always next to each other', () {
      // The whole point of the boustrophedon: you never jump a row, you turn
      // the corner and carry on.
      for (var n = 1; n < kLastSquare; n++) {
        final a = squareSpot(n);
        final b = squareSpot(n + 1);
        final distance = (a.row - b.row).abs() + (a.col - b.col).abs();
        expect(distance, 1, reason: '$n to ${n + 1}');
      }
    });

    test('rows alternate direction all the way up', () {
      for (var row = 0; row < 10; row++) {
        final fromBottom = 9 - row;
        final first = squareSpot(fromBottom * 10 + 1);
        final last = squareSpot(fromBottom * 10 + 10);
        expect(first.row, row);
        expect(last.row, row);
        if (fromBottom.isEven) {
          expect(first.col, 0, reason: 'row $row should run left to right');
          expect(last.col, 9);
        } else {
          expect(first.col, 9, reason: 'row $row should run right to left');
          expect(last.col, 0);
        }
      }
    });
  });

  group('token colours', () {
    test('the first six players all get a different one', () {
      final seen = {for (var seat = 0; seat < 6; seat++) tokenColour(seat)};
      expect(seen, hasLength(6));
    });

    test('a seventh seat wraps rather than crashing', () {
      expect(tokenColour(6), tokenColour(0));
    });
  });
}
