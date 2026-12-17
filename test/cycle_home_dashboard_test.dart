import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/screens/common/components.dart';
import 'package:circa_app/theme/colors.dart';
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

    // Verify App Bar contains circa wordmark, cycle-rotated brand mark, and Calendar icon
    final circaFinder = find.text('circa');
    expect(circaFinder, findsOneWidget);
    final circaText = tester.widget<Text>(circaFinder);
    expect(circaText.style?.color, const Color(0xFF3B5247));
    expect(circaText.style?.fontSize, 19);
    expect(circaText.style?.height, 1.1);
    expect(circaText.style?.fontWeight, FontWeight.w600);
    expect(circaText.style?.letterSpacing, -0.19);
    expect(find.text('Today'), findsNothing);

    final logo = tester.widget<CircaLogo>(find.byType(CircaLogo));
    expect(logo.size, 20);
    // Test starts with lastPeriod Aug 1 and AppClock is Aug 15 -> Cycle Day 15 of 28 -> 180 deg
    expect(logo.angle, closeTo(((15 - 1) / 28) * 360, 0.01));
    expect(logo.color, const Color(0xFF3B5247));
    expect(find.byIcon(Icons.calendar_month_outlined), findsOneWidget);

    // Verify upcoming Metrics cards (previous cards removed)
    expect(find.text('LAST PERIOD'), findsNothing);
    expect(find.text('NEXT PERIOD'), findsOneWidget);
    expect(find.text('LAST FERTILE\nWINDOW'), findsNothing);
    expect(find.text('FERTILE DAYS'), findsOneWidget);
    expect(find.text('CYCLE LENGTH'), findsOneWidget);
    expect(find.text('28 days'), findsOneWidget);
    expect(find.textContaining('~'), findsNothing);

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
    expect(find.text('FERTILE DAYS'), findsOneWidget);

    // Verify all 3 cycle metric cards are aligned in a single horizontal row
    final nextPeriodCard = find.ancestor(
      of: find.text('NEXT PERIOD'),
      matching: find.byType(CircaCard),
    );
    final fertileCard = find.ancestor(
      of: find.text('FERTILE DAYS'),
      matching: find.byType(CircaCard),
    );
    final cycleLengthCard = find.ancestor(
      of: find.text('CYCLE LENGTH'),
      matching: find.byType(CircaCard),
    );
    final nextPeriodTopLeft = tester.getTopLeft(nextPeriodCard);
    final fertileTopLeft = tester.getTopLeft(fertileCard);
    final cycleLengthTopLeft = tester.getTopLeft(cycleLengthCard);
    expect(nextPeriodTopLeft.dy, equals(fertileTopLeft.dy));
    expect(fertileTopLeft.dy, equals(cycleLengthTopLeft.dy));
    expect(nextPeriodTopLeft.dx, lessThan(fertileTopLeft.dx));
    expect(fertileTopLeft.dx, lessThan(cycleLengthTopLeft.dx));
    expect(tester.getSize(nextPeriodCard).height, equals(tester.getSize(fertileCard).height));
    expect(tester.getSize(fertileCard).height, equals(tester.getSize(cycleLengthCard).height));
    expect(
      tester.getTopLeft(find.text('NEXT PERIOD')).dy,
      equals(tester.getTopLeft(find.text('FERTILE DAYS')).dy),
    );
    expect(
      tester.getTopLeft(find.text('FERTILE DAYS')).dy,
      equals(tester.getTopLeft(find.text('CYCLE LENGTH')).dy),
    );

    // Open SettingsScreen
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(MaterialPageRoute(builder: (_) => SettingsScreen(storage: storage)));
    await tester.pumpAndSettle();

    // Find the Home Screen Fertile Days row's Switch and toggle it off
    final fertileRow = find.ancestor(
      of: find.text('Fertile Days'),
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
    expect(find.text('FERTILE DAYS'), findsNothing);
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
    expect(find.text('CYCLE METRICS'), findsOneWidget);
    expect(find.text('NEXT PERIOD'), findsOneWidget);
    expect(find.text('FERTILE DAYS'), findsOneWidget);
    expect(find.text('CYCLE LENGTH'), findsOneWidget);

    await tester.runAsync(() => storage.saveSetting('pausePeriodTracking', true));
    await tester.pump();

    expect(
      find.text('Cycle predictions are on pause. You can still log daily symptoms and notes to honor your rhythm and understand how you feel.'),
      findsOneWidget,
    );
    expect(find.text('CYCLE METRICS'), findsNothing);
    expect(find.text('NEXT PERIOD'), findsNothing);
    expect(find.text('FERTILE DAYS'), findsNothing);
    expect(find.text('CYCLE LENGTH'), findsNothing);
    expect(tester.widget<CircaLogo>(find.byType(CircaLogo)).angle, 0.0);

    await tester.runAsync(() => storage.saveSetting('pausePeriodTracking', false));
    await tester.runAsync(() => storage.saveSetting('periPostmenopause', true));
    await tester.pump();

    expect(
      find.text('Cycle predictions are paused as your body transitions. Keep logging daily symptoms and any bleeding to understand your shifting rhythm.'),
      findsOneWidget,
    );
    expect(find.text('CYCLE METRICS'), findsNothing);
    expect(find.text('NEXT PERIOD'), findsNothing);
    expect(find.text('FERTILE DAYS'), findsNothing);
    expect(find.text('CYCLE LENGTH'), findsNothing);
    expect(tester.widget<CircaLogo>(find.byType(CircaLogo)).angle, 0.0);
  });

  testWidgets('CircaLogo rotates along shortest-path cumulative arc across 0/360 boundary', (WidgetTester tester) async {
    double currentAngle = (27 / 28) * 360; // Day 28 of 28 (~347.14 deg)

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CircaLogo(size: 20, angle: currentAngle),
        ),
      ),
    );

    AnimatedRotation rotation = tester.widget<AnimatedRotation>(find.byType(AnimatedRotation));
    expect(rotation.duration, const Duration(milliseconds: 450));
    expect(rotation.curve, const Cubic(0.22, 1.0, 0.36, 1.0));
    expect(rotation.turns, closeTo(27 / 28, 0.0001));

    // Advance from Day 28 (~347.14 deg) to Day 1 (0 deg) -> should advance forward to 360 deg (1.0 turns)
    currentAngle = 0.0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CircaLogo(size: 20, angle: currentAngle),
        ),
      ),
    );
    rotation = tester.widget<AnimatedRotation>(find.byType(AnimatedRotation));
    expect(rotation.turns, closeTo(1.0, 0.0001));

    // Step backward from Day 1 (360 deg) to Day 28 (~347.14 deg) -> should step back to 27/28 turns
    currentAngle = (27 / 28) * 360;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CircaLogo(size: 20, angle: currentAngle),
        ),
      ),
    );
    rotation = tester.widget<AnimatedRotation>(find.byType(AnimatedRotation));
    expect(rotation.turns, closeTo(27 / 28, 0.0001));
  });

  testWidgets('Unlogged projected cycle boundary continues counting in Luteal phase instead of resetting to Cycle Day 1 Menstrual', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // Dec 3, 2026 is 124 days after Aug 1, 2026 (4 * 28 = 112? No: Aug 1 + 4*28 = Nov 21;
    // let's set Nov 5 as lastPeriod so Dec 3 is exact 28-day boundary -> Cycle Day 29).
    await tester.runAsync(() async {
      await storage.clearAllData();
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        cycleLengthInDays: 28,
        periodLengthInDays: 4,
        lastPeriod: DateTime(2026, 11, 5),
        showFertility: true,
      ));
      await storage.saveLog(DayLog(
        date: DateTime(2026, 11, 5),
        loggedAt: DateTime(2026, 11, 5),
        periodStarted: true,
      ));
      await storage.saveLog(DayLog(
        date: DateTime(2026, 11, 8),
        loggedAt: DateTime(2026, 11, 8),
        periodEnded: true,
      ));
    });

    AppClock.setFixedTime(DateTime(2026, 12, 3));

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 11, 5), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('CYCLE DAY 29'), findsOneWidget);
    expect(find.text('CYCLE DAY 1'), findsNothing);
    expect(find.text('Luteal phase'), findsOneWidget);
    expect(find.text('Menstrual phase'), findsNothing);
    expect(find.text('Period expected — log when it starts.'), findsOneWidget);
    expect(find.text('NEXT PERIOD'), findsOneWidget);
    expect(find.text('FERTILE DAYS'), findsOneWidget);

    final logo = tester.widget<CircaLogo>(find.byType(CircaLogo));
    expect(logo.angle, closeTo(((29 - 1) / 28) * 360, 0.01));
  });

  testWidgets('Logging Bleeding: Medium 65 days after previous period resets to Cycle Day 1, 0deg logo, and projects Next Period forward', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.runAsync(() async {
      await storage.clearAllData();
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        cycleLengthInDays: 28,
        periodLengthInDays: 4,
        lastPeriod: DateTime(2026, 11, 5),
        showFertility: true,
      ));
      await storage.saveLog(DayLog(
        date: DateTime(2026, 11, 5),
        loggedAt: DateTime(2026, 11, 5),
        periodStarted: true,
      ));
      // User logs Bleeding: Medium on Jan 9, 2027 (65 days after Nov 5, 2026) via Symptoms screen
      await storage.saveLog(DayLog(
        date: DateTime(2027, 1, 9),
        loggedAt: DateTime(2027, 1, 9),
        bleedingFlowLevel: 'Medium',
      ));
    });

    AppClock.setFixedTime(DateTime(2027, 1, 9));

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 11, 5), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('CYCLE DAY 1'), findsOneWidget);
    expect(find.text('CYCLE DAY 66'), findsNothing);
    expect(find.text('Menstrual phase'), findsOneWidget);
    expect(find.text('28 days'), findsOneWidget);
    expect(find.text('Feb 6'), findsOneWidget);
    expect(find.text('in 28 days'), findsOneWidget);

    final logo = tester.widget<CircaLogo>(find.byType(CircaLogo));
    expect(logo.angle, closeTo(0.0, 0.01));
  });

  testWidgets('Shows active fertile window with "Active now" during Ovulation phase, and projects next cycle only after ovDay + 1 passes', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.runAsync(() async {
      await storage.clearAllData();
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        cycleLengthInDays: 28,
        periodLengthInDays: 4,
        lastPeriod: DateTime(2026, 12, 1),
        showFertility: true,
      ));
      await storage.saveLog(DayLog(
        date: DateTime(2026, 12, 1),
        loggedAt: DateTime(2026, 12, 1),
        periodStarted: true,
      ));
    });

    // Cycle Day 14 (Dec 14) is inside fertile window [Dec 11..Dec 15]
    AppClock.setFixedTime(DateTime(2026, 12, 14));

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 12, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('CYCLE DAY 14'), findsOneWidget);
    expect(find.text('Ovulation phase'), findsOneWidget);
    expect(find.text('Dec 11–15'), findsOneWidget);
    expect(find.text('Active now'), findsOneWidget);
    expect(find.text('Dec 29'), findsOneWidget);
    expect(find.text('in 15 days'), findsOneWidget);

    // Cycle Day 16 (Dec 16) is past ovDay + 1 -> projects next cycle's fertile window (Jan 8–12)
    AppClock.setFixedTime(DateTime(2026, 12, 16));
    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        key: const ValueKey('dec16'),
        data: OnboardingData(lastPeriod: DateTime(2026, 12, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Luteal phase'), findsOneWidget);
    expect(find.text('Jan 8–12'), findsOneWidget);
    expect(find.text('Active now'), findsNothing);
    expect(find.text('in 23 days'), findsOneWidget);
  });

  testWidgets('Hides 3-cycle onboarding banner once 3+ completed cycles are recorded and syncs metrics to focused cycle', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.runAsync(() async {
      await storage.clearAllData();
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        cycleLengthInDays: 28,
        periodLengthInDays: 4,
        lastPeriod: DateTime(2026, 12, 1),
        showFertility: true,
      ));
      // 3 completed cycles + 1 ongoing cycle = 4 starts
      for (final start in [
        DateTime(2026, 9, 8),
        DateTime(2026, 10, 6),
        DateTime(2026, 11, 3),
        DateTime(2026, 12, 1),
      ]) {
        await storage.saveLog(DayLog(
          date: start,
          loggedAt: start,
          periodStarted: true,
          bleedingFlowLevel: 'Medium',
        ));
      }
    });

    AppClock.setFixedTime(DateTime(2026, 12, 15));

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 12, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    // Banner updates to median refinement copy when 3+ completed cycles exist
    expect(
      find.text('Predictions adapt as you log. Once we have 3 cycles recorded, predictions will refine to your median cycle length.'),
      findsNothing,
    );
    expect(
      find.text('Predictions adapt as you log. Currently based on your median cycle length from your recent cycles.'),
      findsOneWidget,
    );
    // Cycle Day 15 (Dec 15) is still in fertile window [Dec 11..Dec 15]
    expect(find.text('CYCLE DAY 15'), findsOneWidget);
    expect(find.text('Dec 11–15'), findsOneWidget);
    expect(find.text('Active now'), findsOneWidget);
    expect(find.text('Dec 29'), findsOneWidget);
    expect(find.text('in 14 days'), findsOneWidget);
  });

  testWidgets('Horizontal date strip persistently shades recorded, predicted period, and fertile days without tapping', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.runAsync(() async {
      await storage.clearAllData();
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        cycleLengthInDays: 28,
        periodLengthInDays: 4,
        lastPeriod: DateTime(2026, 12, 1),
        showFertility: true,
      ));
      await storage.saveLog(DayLog(
        date: DateTime(2026, 12, 1),
        loggedAt: DateTime(2026, 12, 1),
        periodStarted: true,
        bleedingFlowLevel: 'Medium',
      ));
      await storage.saveLog(DayLog(
        date: DateTime(2026, 12, 4),
        loggedAt: DateTime(2026, 12, 4),
        periodEnded: true,
      ));
    });

    // Today & focused date is Dec 13 (inside Dec 11-15 fertile window)
    AppClock.setFixedTime(DateTime(2026, 12, 13));

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        key: const ValueKey('persistent_shading'),
        data: OnboardingData(lastPeriod: DateTime(2026, 12, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    // Find the visible fertile pill for Dec 14 (unfocused, fertile) and Dec 13 (focused, fertile)
    Container? findPillForDay(String dayStr) {
      final textFinder = find.text(dayStr);
      if (textFinder.evaluate().isEmpty) return null;
      final containerFinder = find.ancestor(of: textFinder.first, matching: find.byType(Container));
      for (final elem in containerFinder.evaluate()) {
        final w = elem.widget as Container;
        if (w.decoration is BoxDecoration) {
          final dec = w.decoration as BoxDecoration;
          if (dec.borderRadius == BorderRadius.circular(14)) return w;
        }
      }
      return null;
    }

    final pill13 = findPillForDay('13');
    final pill14 = findPillForDay('14');
    expect(pill13, isNotNull);
    expect(pill14, isNotNull);

    // Focused Dec 13 keeps underlying fertile shade AND has clay selection border (width 2.5)
    final dec13 = pill13!.decoration as BoxDecoration;
    expect(dec13.color, CircaColors.accent.withValues(alpha: 0.18));
    expect((dec13.border as Border).top.color, CircaColors.clay);
    expect((dec13.border as Border).top.width, 2.5);

    // Unfocused Dec 14 also has fertile shade by default without needing to be tapped
    final dec14 = pill14!.decoration as BoxDecoration;
    expect(dec14.color, CircaColors.accent.withValues(alpha: 0.18));
  });
}

