import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/shell/widgets/hold_to_reveal.dart';

Widget _harness({
  HideFrom hideFrom = HideFrom.everyoneElse,
  String viewerName = 'Ragav',
  VoidCallback? onRevealed,
}) => MaterialApp(
  home: Scaffold(
    body: HoldToReveal(
      hideFrom: hideFrom,
      viewerName: viewerName,
      onRevealed: onRevealed,
      builder: (_) => const Text('CROCODILE'),
    ),
  ),
);

void main() {
  group('the secret stays hidden unless deliberately held', () {
    testWidgets('nothing is shown at rest', (tester) async {
      await tester.pumpWidget(_harness());

      expect(find.text('CROCODILE'), findsNothing);
      expect(find.text('Hold to reveal'), findsOneWidget);
    });

    testWidgets('a tap does not reveal', (tester) async {
      await tester.pumpWidget(_harness());

      await tester.tap(find.byType(HoldToReveal));
      await tester.pumpAndSettle();

      // This is the rule that protects a phone being passed around a circle.
      // A tap-to-toggle reveal eventually shows the wrong person the word.
      expect(find.text('CROCODILE'), findsNothing);
    });

    testWidgets('a press shorter than the arm delay does not reveal', (
      tester,
    ) async {
      await tester.pumpWidget(_harness());

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(HoldToReveal)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(find.text('CROCODILE'), findsNothing);
    });

    testWidgets('a sustained hold reveals', (tester) async {
      var revealedCalls = 0;
      await tester.pumpWidget(_harness(onRevealed: () => revealedCalls++));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(HoldToReveal)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('CROCODILE'), findsOneWidget);
      expect(revealedCalls, 1);

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('releasing hides it again immediately', (tester) async {
      await tester.pumpWidget(_harness());

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(HoldToReveal)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('CROCODILE'), findsOneWidget);

      await gesture.up();
      await tester.pump();

      expect(find.text('CROCODILE'), findsNothing);
    });

    testWidgets('a cancelled gesture hides it', (tester) async {
      await tester.pumpWidget(_harness());

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(HoldToReveal)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('CROCODILE'), findsOneWidget);

      await gesture.cancel();
      await tester.pump();

      expect(find.text('CROCODILE'), findsNothing);
    });
  });

  group('hideFrom wording', () {
    testWidgets('everyoneElse names the one person allowed to look', (
      tester,
    ) async {
      await tester.pumpWidget(_harness(hideFrom: HideFrom.everyoneElse));

      expect(find.textContaining('Only Ragav'), findsOneWidget);
    });

    testWidgets('chosenPlayer names the one person who must not look', (
      tester,
    ) async {
      await tester.pumpWidget(_harness(hideFrom: HideFrom.chosenPlayer));

      expect(find.textContaining('Everyone except Ragav'), findsOneWidget);
      expect(find.textContaining('can look'), findsOneWidget);
    });
  });

  testWidgets('hidden content is excluded from the semantics tree', (
    tester,
  ) async {
    // A screen reader must not read out a word that is not on screen.
    await tester.pumpWidget(_harness());

    final handle = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('CROCODILE')), findsNothing);
    handle.dispose();
  });
}
