import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/screens/common/components.dart';
import 'package:circa_app/screens/onboarding/gestation_date_screen.dart';
import 'package:circa_app/screens/onboarding/np_hormones_screen.dart';
import 'package:circa_app/screens/onboarding/pregnancy_question_screen.dart';
import 'package:circa_app/theme/colors.dart';

void main() {
  testWidgets('PregnancyQuestionScreen renders warm cream background, no choice card symbols, and aligned cards',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PregnancyQuestionScreen(data: OnboardingData()),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, CircaColors.warmCream);

    expect(find.text('Would you like to include pregnancy tracking?'), findsOneWidget);
    expect(find.text('This helps us set up the right dashboard for you.'), findsOneWidget);

    // Baby face and question mark icons removed
    expect(find.byIcon(Icons.child_care_outlined), findsNothing);
    expect(find.byIcon(Icons.help_outline), findsNothing);

    final cards = find.byType(CircaChoiceCard);
    expect(cards, findsNWidgets(2));

    for (final cardFinder in [cards.at(0), cards.at(1)]) {
      // No custom geometric icon or symbol badge inside cards
      expect(
        find.descendant(of: cardFinder, matching: find.byType(CustomPaint)),
        findsNothing,
      );
      expect(
        find.descendant(of: cardFinder, matching: find.byType(Icon)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cardFinder, matching: find.byIcon(Icons.chevron_right_rounded)),
        findsOneWidget,
      );

      final row = tester.widget<Row>(
        find.descendant(of: cardFinder, matching: find.byType(Row)),
      );
      expect(row.crossAxisAlignment, CrossAxisAlignment.center);

      final animatedContainer = tester.widget<AnimatedContainer>(
        find.descendant(of: cardFinder, matching: find.byType(AnimatedContainer)),
      );
      final decoration = animatedContainer.decoration! as BoxDecoration;
      expect(decoration.borderRadius, BorderRadius.circular(16));
      final border = decoration.border! as Border;
      expect(border.top.width, 1.0);
    }
  });

  testWidgets('PregnancyQuestionScreen navigates on card tap', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PregnancyQuestionScreen(data: OnboardingData()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Yes, please'));
    await tester.pumpAndSettle();
    expect(find.byType(GestationDateScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('No, or not sure'));
    await tester.pumpAndSettle();
    expect(find.byType(NpHormonesScreen), findsOneWidget);
  });
}
