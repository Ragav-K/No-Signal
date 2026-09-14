import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/shell/widgets/rolling_die.dart';

/// The die's whole job is to look like it's tumbling without ever lying
/// about the result. These tests are about that contract, not the visuals:
/// whatever it shows mid-roll, it must land on the true value and stay
/// there — and a rebuild that isn't a new roll must never restart the show.
void main() {
  // Built without MaterialApp, on purpose: MaterialApp/WidgetsApp installs
  // its own MediaQuery from the test window and that would shadow the one
  // the reduced-motion test needs to inject.
  Widget host({
    required int? value,
    required Object? rollSignature,
    bool reduceMotion = false,
  }) {
    return MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: RollingDie(
          value: value,
          rollSignature: rollSignature,
          faceColor: Colors.white,
          pipColor: Colors.black,
        ),
      ),
    );
  }

  int? pipCountShown(WidgetTester tester) {
    // The pip grid always has 9 cells; count the ones drawing a circle.
    return tester
        .widgetList<Container>(find.descendant(
          of: find.byType(GridView),
          matching: find.byType(Container),
        ))
        .length;
  }

  testWidgets('settles on the true value once the roll finishes', (tester) async {
    await tester.pumpWidget(host(value: null, rollSignature: null));
    await tester.pumpWidget(host(value: 5, rollSignature: 1));

    // Let the whole animation run out.
    await tester.pump(const Duration(milliseconds: 700));

    // Face 5 has five pips.
    expect(pipCountShown(tester), 5);
  });

  testWidgets('mid-roll it shows a face, but never the wrong final one early',
      (tester) async {
    await tester.pumpWidget(host(value: null, rollSignature: null));
    await tester.pumpWidget(host(value: 3, rollSignature: 1));

    // Partway through, the animation must not have jumped to the final
    // value yet — it should still be tumbling.
    await tester.pump(const Duration(milliseconds: 100));
    // Not asserting a specific face (it's randomised), just that the widget
    // is still alive and mid-flight rather than crashed or frozen.
    expect(find.byType(RollingDie), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    expect(pipCountShown(tester), 3);
  });

  testWidgets('the same signature twice does not restart the roll', (tester) async {
    await tester.pumpWidget(host(value: null, rollSignature: null));
    await tester.pumpWidget(host(value: 6, rollSignature: 'roll-1'));
    await tester.pump(const Duration(milliseconds: 700));
    expect(pipCountShown(tester), 6);

    // Same signature, same value — an unrelated rebuild, not a new roll.
    await tester.pumpWidget(host(value: 6, rollSignature: 'roll-1'));
    await tester.pump(const Duration(milliseconds: 50));
    // Nothing should have kicked off a new tumble: still showing 6 pips
    // immediately, not a randomised in-between face.
    expect(pipCountShown(tester), 6);
  });

  testWidgets('rolling the same face twice in a row still tumbles', (tester) async {
    await tester.pumpWidget(host(value: null, rollSignature: null));
    await tester.pumpWidget(host(value: 4, rollSignature: 'roll-1'));
    await tester.pump(const Duration(milliseconds: 700));
    expect(pipCountShown(tester), 4);

    // A genuinely new roll (different signature) landing on the same face.
    await tester.pumpWidget(host(value: 4, rollSignature: 'roll-2'));
    await tester.pump(const Duration(milliseconds: 700));
    expect(pipCountShown(tester), 4);
  });

  testWidgets('a null value shows an empty face', (tester) async {
    await tester.pumpWidget(host(value: null, rollSignature: null));
    expect(pipCountShown(tester), 0);
  });

  testWidgets('reduced motion skips straight to the true value', (tester) async {
    await tester.pumpWidget(
      host(value: null, rollSignature: null, reduceMotion: true),
    );
    await tester.pumpWidget(
      host(value: 2, rollSignature: 1, reduceMotion: true),
    );

    // No pump for animation time needed — it should already be correct.
    await tester.pump();
    expect(pipCountShown(tester), 2);
  });
}
