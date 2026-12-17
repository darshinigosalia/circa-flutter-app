import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/screens/track/symptoms_sub_screen.dart';

void main() {
  testWidgets('SymptomsSubScreen shows top-right check only while bottom Save button is offscreen', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final draft = DayLog(
      date: DateTime(2026, 12, 17),
      loggedAt: DateTime(2026, 12, 17, 12),
    );

    await tester.pumpWidget(MaterialApp(
      home: SymptomsSubScreen(draft: draft),
    ));
    await tester.pumpAndSettle();

    final appBarOpacityFinder = find.descendant(
      of: find.byType(AppBar),
      matching: find.byType(AnimatedOpacity),
    );

    // At top of list: bottom Save button is offscreen, top-right check is visible and enabled
    final opacityAtTop = tester.widget<AnimatedOpacity>(appBarOpacityFinder);
    expect(opacityAtTop.opacity, equals(1.0));
    final iconBtnAtTop = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.check),
    );
    expect(iconBtnAtTop.onPressed, isNotNull);

    // Scroll down until inline Save button is visible in the viewport
    await tester.scrollUntilVisible(
      find.text('Save'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // Top-right check is hidden and disabled while bottom Save is visible
    final opacityAtBottom = tester.widget<AnimatedOpacity>(appBarOpacityFinder);
    expect(opacityAtBottom.opacity, equals(0.0));
    final iconBtnAtBottom = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.check),
    );
    expect(iconBtnAtBottom.onPressed, isNull);
    expect(find.text('Save'), findsOneWidget);
  });
}
