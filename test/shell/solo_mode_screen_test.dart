import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:no_signal/shell/screens/solo_mode_screen.dart';
import 'package:no_signal/theme.dart';

void main() {
  Widget buildScreen() =>
      MaterialApp(theme: AppTheme.sticker(), home: const SoloModeScreen());

  testWidgets('search filters the solo game catalogue', (tester) async {
    await tester.pumpWidget(buildScreen());

    expect(find.text('Sudoku'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Search solo games'),
      'wordle',
    );
    await tester.pump();

    expect(find.text('Wordle'), findsOneWidget);
    expect(find.text('Sudoku'), findsNothing);
    expect(find.text('1 available'), findsOneWidget);
  });

  testWidgets('category chips narrow the catalogue', (tester) async {
    await tester.pumpWidget(buildScreen());

    await tester.tap(find.text('Word').first);
    await tester.pump();

    expect(find.text('Wordle'), findsOneWidget);
    expect(find.text('Anagram'), findsOneWidget);
    expect(find.text('Sudoku'), findsNothing);
    expect(find.text('4 available'), findsOneWidget);
  });

  testWidgets('a game card opens its playable screen', (tester) async {
    await tester.pumpWidget(buildScreen());

    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sudoku'));
    await tester.pumpAndSettle();

    expect(find.text('SUDOKU'), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
  });
}
