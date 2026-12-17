import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/screens/onboarding/np_anchor_screen.dart';

void main() {
  testWidgets('NpAnchorScreen shows non-blocking helper notice for intervals < 7 and hides for >= 7', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NpAnchorScreen(
          data: OnboardingData(cycleType: CycleType.noPeriods, isPregnant: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Select "Shot day" (default 7 days)
    await tester.tap(find.text('Shot day'));
    await tester.pumpAndSettle();

    // Default 7 -> notice hidden
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsNothing,
    );

    // Step down inline to 6 -> notice appears
    await tester.ensureVisible(find.byIcon(Icons.remove_circle_outline));
    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsOneWidget,
    );

    // Step back up to 7 -> notice disappears
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsNothing,
    );

    // Tap "Every 7 days" to open custom interval dialog
    await tester.ensureVisible(find.text('Every 7 days'));
    await tester.tap(find.text('Every 7 days'));
    await tester.pumpAndSettle();

    // Enter 5 -> notice appears
    await tester.enterText(find.byType(TextField), '5');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsOneWidget,
    );

    // Enter 10 -> notice hides
    await tester.enterText(find.byType(TextField), '10');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsNothing,
    );

    // Enter 4 and Save -> not blocked
    await tester.enterText(find.byType(TextField), '4');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Every 4 days'), findsOneWidget);
  });
}
