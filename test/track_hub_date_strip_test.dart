import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/screens/track/track_hub_screen.dart';
import 'package:circa_app/screens/home/cycle_home_screen.dart';
import 'package:circa_app/screens/common/horizontal_date_strip.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/theme/colors.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late StorageService storage;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('track_hub_test_dir_');
    Hive.init(tempDir.path);
    storage = StorageService(boxSuffix: 'track_test_box');
    await storage.init();
  });

  tearDownAll(() async {
    Hive.resetAdapters();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  testWidgets('TrackHubScreen renders unified pill date strip and responds to date selection', (WidgetTester tester) async {
    final testDate = DateTime(2026, 8, 12);

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: testDate,
        storage: storage,
        data: OnboardingData(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(HorizontalDateStrip), findsOneWidget);
    // Verify weekday above day number (2026-08-12 is a Wednesday)
    expect(find.text('12'), findsWidgets);
    expect(find.text('WED'), findsWidgets);

    // Tap day 11 pill if present
    final day11Finder = find.text('11');
    expect(day11Finder, findsWidgets);
    await tester.tap(day11Finder.first);
    await tester.pumpAndSettle();
    expect(find.text('Logging for Tue, Aug 11'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TrackHubScreen applies persistent period and fertile shading across pills', (WidgetTester tester) async {
    await storage.clearAllData();
    final cycleStart = DateTime(2026, 8, 1);
    await storage.saveProfile(UserProfile(
      cycleType: CycleType.periods,
      lastPeriod: cycleStart,
      cycleLengthInDays: 28,
      periodLengthInDays: 4,
      showFertility: true,
    ));
    await storage.saveLog(DayLog(
      date: cycleStart,
      loggedAt: DateTime(2026, 8, 1, 9),
      periodStarted: true,
    ));
    await storage.saveLog(DayLog(
      date: DateTime(2026, 8, 4),
      loggedAt: DateTime(2026, 8, 4, 9),
      periodEnded: true,
    ));

    // Select a day in the fertile window (cycleStart + 10 = Aug 11 for 28-day cycle)
    final fertileDate = DateTime(2026, 8, 12);
    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: fertileDate,
        storage: storage,
        data: OnboardingData(lastPeriod: cycleStart, periodLengthInDays: 4, showFertility: true),
      ),
    ));
    await tester.pumpAndSettle();

    // Verify fertile tint is present on the selected/nearby fertile pills without tapping
    final containers = tester.widgetList<Container>(
      find.descendant(of: find.byType(HorizontalDateStrip), matching: find.byType(Container)),
    );
    final hasFertileTint = containers.any((c) {
      final dec = c.decoration;
      return dec is BoxDecoration && dec.color == CircaColors.accent.withValues(alpha: 0.18);
    });
    expect(hasFertileTint, isTrue);

    await storage.clearAllData();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TrackHubScreen shows MONTH YEAR and Back to Today and aligns vertically with CycleHomeScreen', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final pastDate = DateTime(2026, 8, 12);
    await storage.clearAllData();
    await storage.saveProfile(UserProfile(
      cycleType: CycleType.periods,
      lastPeriod: DateTime(2026, 8, 1),
      cycleLengthInDays: 28,
      periodLengthInDays: 4,
      showFertility: false,
    ));

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: pastDate,
        storage: storage,
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('AUGUST 2026'), findsOneWidget);
    expect(find.text('Back to Today'), findsOneWidget);

    final trackStripY = tester.getTopLeft(find.byType(HorizontalDateStrip)).dy;
    final trackSectionY = tester.getTopLeft(find.byType(CalendarStripSection)).dy;

    await tester.tap(find.text('Back to Today'));
    await tester.pumpAndSettle();
    expect(find.text("What would you like to log?"), findsOneWidget);

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 8, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    final homeStripY = tester.getTopLeft(find.byType(HorizontalDateStrip)).dy;
    final homeSectionY = tester.getTopLeft(find.byType(CalendarStripSection)).dy;

    expect(trackSectionY, equals(homeSectionY));
    expect(trackStripY, equals(homeStripY));

    await storage.clearAllData();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TrackHubScreen top right calendar icon opens date picker', (WidgetTester tester) async {
    final testDate = DateTime(2026, 8, 12);

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: testDate,
        storage: storage,
        data: OnboardingData(),
      ),
    ));
    await tester.pumpAndSettle();

    // Find and tap the calendar icon button on the top right
    final calendarIconFinder = find.byIcon(Icons.calendar_today_outlined);
    expect(calendarIconFinder, findsOneWidget);

    await tester.tap(calendarIconFinder);
    await tester.pumpAndSettle();

    // Verify calendar dialog opens
    expect(find.byType(DatePickerDialog), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
