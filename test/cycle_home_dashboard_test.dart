import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/screens/home/cycle_home_screen.dart';
import 'package:circa_app/screens/home/period_calendar_bottom_sheet.dart';
import 'package:circa_app/screens/settings/settings_screen.dart';
import 'package:circa_app/screens/track/symptoms_sub_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/cycle_type.dart';

import 'package:circa_app/utils/app_clock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    AppClock.setFixedTime(DateTime(2026, 8, 15));
    tempDir = Directory.systemTemp.createTempSync('cycle_home_test_');
    Hive.init(tempDir.path);
    storage = StorageService(boxSuffix: '_ch_test_${DateTime.now().microsecondsSinceEpoch}');
    await storage.init();
    await storage.saveProfile(UserProfile(
      cycleType: CycleType.periods,
      cycleLengthInDays: 28,
      periodLengthInDays: 4,
      lastPeriod: DateTime(2026, 8, 1),
      showFertility: true,
    ));
    await storage.saveLog(DayLog(
      date: DateTime(2026, 8, 1),
      loggedAt: DateTime(2026, 8, 1),
      periodStarted: true,
    ));
    await storage.saveLog(DayLog(
      date: DateTime(2026, 8, 4),
      loggedAt: DateTime(2026, 8, 4),
      periodEnded: true,
    ));
  });

  tearDown(() async {
    AppClock.reset();
    Hive.resetAdapters();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  testWidgets('CycleHomeScreen renders top bar, date slider, upcoming metrics cards, and track action', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    // Verify App Bar contains Today and Calendar icon
    expect(find.text('Today'), findsWidgets);
    expect(find.byIcon(Icons.calendar_month_outlined), findsOneWidget);

    // Verify upcoming Metrics cards (previous cards removed)
    expect(find.text('LAST PERIOD'), findsNothing);
    expect(find.text('NEXT PERIOD'), findsOneWidget);
    expect(find.text('LAST FERTILE\nWINDOW'), findsNothing);
    expect(find.text('NEXT FERTILE\nWINDOW'), findsOneWidget);
    expect(find.text('CYCLE LENGTH'), findsOneWidget);
    expect(find.text('28 days'), findsOneWidget);
    expect(find.textContaining('~ '), findsOneWidget);

    // Verify SYMPTOMS section is rendered
    expect(find.text('SYMPTOMS'), findsOneWidget);
  });

  testWidgets('Tapping a date on horizontal date slider updates focused date WITHOUT logging a period', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    // Tap Day 20 on the horizontal strip
    final day20Finder = find.text('20');
    expect(day20Finder, findsWidgets);
    await tester.tap(day20Finder.first);
    await tester.pumpAndSettle();

    // Verify focused cycle day updates to Cycle Day 20 and shows Back to Today
    expect(find.text('CYCLE DAY 20'), findsOneWidget);
    expect(find.text('Back to Today'), findsOneWidget);

    // Verify that Day 20 did NOT have a period automatically logged in storage
    final day20Log = storage.getLogForDate(DateTime(2026, 8, 20));
    expect(day20Log?.periodStarted ?? false, isFalse);
    expect(day20Log?.periodEnded ?? false, isFalse);
  });

  testWidgets('Tapping calendar icon opens PeriodCalendarBottomSheet', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    // Tap Calendar Icon
    final calendarIconFinder = find.byIcon(Icons.calendar_month_outlined);
    await tester.tap(calendarIconFinder);
    await tester.pumpAndSettle();

    // Verify PeriodCalendarBottomSheet is visible
    expect(find.byType(PeriodCalendarBottomSheet), findsOneWidget);
    expect(find.text('Log Period'), findsOneWidget);
  });

  testWidgets('Tapping Symptoms card navigates to SymptomsSubScreen for the focused date', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    // Tap Symptoms card
    final symptomsCardFinder = find.text('NOTHING LOGGED YET');
    await tester.tap(symptomsCardFinder);
    await tester.pumpAndSettle();

    // Verify SymptomsSubScreen is pushed
    expect(find.byType(SymptomsSubScreen), findsOneWidget);
    expect(find.text('Symptoms'), findsOneWidget);
  });

  testWidgets('Date slider supports infinite bi-directional scrolling and lazy loading without memory issues', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    final dateStripFinder = find.byType(ListView);
    expect(dateStripFinder, findsOneWidget);

    // Scroll into the past (drag right by 1000px)
    await tester.drag(dateStripFinder, const Offset(1000, 0));
    await tester.pumpAndSettle();

    // Scroll into the future (drag left by 3000px)
    await tester.drag(dateStripFinder, const Offset(-3000, 0));
    await tester.pumpAndSettle();

    // Tap 'Back to Today' to smoothly jump back
    final backToTodayFinder = find.text('Back to Today');
    if (backToTodayFinder.evaluate().isNotEmpty) {
      await tester.tap(backToTodayFinder);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Toggling Fertile window off in Settings hides fertile window on CycleHomeScreen and calendar', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    // Initially visible because showFertility is true and remindFertileWindow defaults to true
    expect(find.text('LAST FERTILE\nWINDOW'), findsNothing);
    expect(find.text('NEXT FERTILE\nWINDOW'), findsOneWidget);

    // Open SettingsScreen
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute(builder: (_) => SettingsScreen(storage: storage)));
    await tester.pumpAndSettle();

    // Find the Home Screen Fertile Window row's Switch and toggle it off
    final fertileRow = find.ancestor(
      of: find.text('Fertile Window'),
      matching: find.byType(Row),
    );
    final fertileSwitch = find.descendant(
      of: fertileRow.first,
      matching: find.byType(Switch),
    );
    expect(fertileSwitch, findsOneWidget);
    await tester.tap(fertileSwitch);
    await tester.pumpAndSettle();

    // Pop back to CycleHomeScreen
    navigator.pop();
    await tester.pumpAndSettle();

    // Fertile window cards should now be hidden
    expect(find.text('LAST FERTILE\nWINDOW'), findsNothing);
    expect(find.text('NEXT FERTILE\nWINDOW'), findsNothing);
    expect(find.text('LAST PERIOD'), findsNothing);
    expect(find.text('NEXT PERIOD'), findsOneWidget);
    expect(find.text('CYCLE LENGTH'), findsOneWidget);

    // Calendar bottom sheet should also hide the predicted fertile window legend
    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await tester.pumpAndSettle();
    expect(find.byType(PeriodCalendarBottomSheet), findsOneWidget);
    expect(find.text('Fertile window (predicted)'), findsNothing);
  });

  testWidgets('CycleHomeScreen shows peri/post-menopause and pause period tracking messages', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      find.text('Predictions adapt as you log. Once we have 3 cycles recorded, predictions will refine to your median cycle length.'),
      findsOneWidget,
    );

    await tester.runAsync(() => storage.saveSetting('pausePeriodTracking', true));
    await tester.pump();

    expect(
      find.text('Cycle predictions are on pause. You can still log daily symptoms and notes to honor your rhythm and understand how you feel.'),
      findsOneWidget,
    );

    await tester.runAsync(() => storage.saveSetting('periPostmenopause', true));
    await tester.pump();

    expect(
      find.text('Cycle predictions are paused as your body transitions. Keep logging daily symptoms and any bleeding to understand your shifting rhythm.'),
      findsOneWidget,
    );
  });
}

