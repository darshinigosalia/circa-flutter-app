import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/screens/common/components.dart';
import 'package:circa_app/screens/onboarding/date_entry_screen.dart';
import 'package:circa_app/screens/onboarding/pregnancy_question_screen.dart';
import 'package:circa_app/screens/onboarding/track_fork_screen.dart';
import 'package:circa_app/theme/colors.dart';

void main() {
  testWidgets('TrackForkScreen uses warm cream background, no choice card symbols, and aligned layout',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TrackForkScreen(data: OnboardingData()),
      ),
    );
    await tester.pumpAndSettle();

    // Warm cream background (#F9F7F2)
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, CircaColors.warmCream);

    // Header copy
    expect(find.text('GETTING STARTED'), findsOneWidget);
    expect(find.text('What would you like to track?'), findsOneWidget);
    expect(
      find.text("There's no wrong answer; you can always change this later."),
      findsOneWidget,
    );

    // No choice card symbols
    expect(find.byIcon(Icons.water_drop_outlined), findsNothing);
    expect(find.byIcon(Icons.event_repeat_outlined), findsNothing);
    expect(find.byIcon(Icons.eco_outlined), findsNothing);

    // Both choice cards present
    final cards = find.byType(CircaChoiceCard);
    expect(cards, findsNWidgets(2));

    for (final cardFinder in [cards.at(0), cards.at(1)]) {
      expect(find.descendant(of: cardFinder, matching: find.byIcon(Icons.event_repeat_outlined)), findsNothing);
      expect(find.descendant(of: cardFinder, matching: find.byIcon(Icons.eco_outlined)), findsNothing);
      // Only the trailing chevron icon should be inside each card
      expect(find.descendant(of: cardFinder, matching: find.byType(Icon)), findsOneWidget);
      expect(find.descendant(of: cardFinder, matching: find.byIcon(Icons.chevron_right_rounded)), findsOneWidget);
      final row = tester.widget<Row>(
        find.descendant(of: cardFinder, matching: find.byType(Row)),
      );
      expect(row.crossAxisAlignment, CrossAxisAlignment.center);

      final container = tester.widget<AnimatedContainer>(
        find.descendant(of: cardFinder, matching: find.byType(AnimatedContainer)),
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(16));
      final border = decoration.border! as Border;
      expect(border.top.width, 1.0);
    }

    // Verify uniform left margin across back button, eyebrow, title, and both cards
    final backButtonLeft = tester.getTopLeft(find.byType(IconButton)).dx;
    final eyebrowLeft = tester.getTopLeft(find.text('GETTING STARTED')).dx;
    final titleLeft = tester.getTopLeft(find.text('What would you like to track?')).dx;
    final card1Left = tester.getTopLeft(cards.at(0)).dx;
    final card2Left = tester.getTopLeft(cards.at(1)).dx;

    expect(backButtonLeft, 24.0);
    expect(eyebrowLeft, 24.0);
    expect(titleLeft, 24.0);
    expect(card1Left, 24.0);
    expect(card2Left, 24.0);
  });

  testWidgets('TrackForkScreen navigates to DateEntryScreen or PregnancyQuestionScreen on tap',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TrackForkScreen(data: OnboardingData()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('I have a menstrual cycle'));
    await tester.pumpAndSettle();
    expect(find.byType(DateEntryScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text("I don't currently have a period"));
    await tester.pumpAndSettle();
    expect(find.byType(PregnancyQuestionScreen), findsOneWidget);
  });
}
