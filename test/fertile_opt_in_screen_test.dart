import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/screens/common/components.dart';
import 'package:circa_app/screens/onboarding/fertile_opt_in_screen.dart';

void main() {
  testWidgets('FertileOptInScreen renders choice cards without leading symbols',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FertileOptInScreen(data: OnboardingData()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ONE LAST THING'), findsOneWidget);
    expect(find.text('Would you like us to predict your fertile window?'), findsOneWidget);

    expect(find.byIcon(Icons.spa_outlined), findsNothing);
    expect(find.byIcon(Icons.grass_outlined), findsNothing);

    final cards = find.byType(CircaChoiceCard);
    expect(cards, findsNWidgets(2));

    for (final cardFinder in [cards.at(0), cards.at(1)]) {
      // Only the trailing chevron icon should be inside each card
      expect(find.descendant(of: cardFinder, matching: find.byType(Icon)), findsOneWidget);
      expect(
        find.descendant(of: cardFinder, matching: find.byIcon(Icons.chevron_right_rounded)),
        findsOneWidget,
      );
    }
  });
}
