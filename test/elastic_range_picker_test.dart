import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/screens/home/period_calendar_bottom_sheet.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:circa_app/utils/cycle_extractor.dart';
import 'package:circa_app/screens/common/components.dart';
import 'package:circa_app/screens/onboarding/date_entry_screen.dart';
import 'package:circa_app/models/onboarding_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('range_picker_test_');
    Hive.init(tempDir.path);
    storage = StorageService(boxSuffix: '_range_test_${DateTime.now().microsecondsSinceEpoch}');
    await storage.init();
    await storage.saveProfile(UserProfile(
      cycleType: CycleType.periods,
      showFertility: true,
      cycleLengthInDays: 28,
      periodLengthInDays: 4,
      lastPeriod: DateTime(2026, 8, 1),
    ));
  });

  tearDown(() async {
    Hive.resetAdapters();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  testWidgets('PeriodCalendarBottomSheet opens and renders month grid', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => PeriodCalendarBottomSheet.show(
              context,
              storage: storage,
              initialFocusedDate: DateTime(2026, 8, 15),
            ),
            child: const Text('Open Bottom Sheet'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Tap button to open sheet
    await tester.tap(find.text('Open Bottom Sheet'));
    await tester.pumpAndSettle();

    expect(find.text('Log Period'), findsOneWidget);
    expect(find.text('August 2026'), findsOneWidget);
    expect(find.text('Save Period'), findsOneWidget);
  });

  testWidgets('Elastic Range Picker: Scenario A (Initial Tap) sets start date', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 8, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Tap Day 10
    final day10Finder = find.text('10');
    expect(day10Finder, findsOneWidget);
    await tester.tap(day10Finder);
    await tester.pumpAndSettle();

    expect(find.textContaining('Aug 10 (1 day)'), findsOneWidget);
  });

  testWidgets('Elastic Range Picker: Scenario B (Expand Right) sets rangeEnd', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 8, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Tap Day 10 (Scenario A)
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();

    // Tap Day 15 (Scenario B - Expand Right)
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aug 10 – Aug 15 (6 days)'), findsOneWidget);
  });

  testWidgets('Elastic Range Picker: Scenario C (Expand Left) sets rangeStart to earlier date', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 8, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Tap Day 10 (Start at 10)
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();

    // Tap Day 5 (Expand Left from single start) -> Range becomes Aug 5 to Aug 10
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aug 5 – Aug 10 (6 days)'), findsOneWidget);

    // Tap Day 3 (Expand Left from range [5, 10]) -> Range becomes Aug 3 to Aug 10
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aug 3 – Aug 10 (8 days)'), findsOneWidget);
  });

  testWidgets('Elastic Range Picker: Scenario D (Contract) contracts rangeEnd when tapping inside range', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 8, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Select range [5, 15]
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aug 5 – Aug 15 (11 days)'), findsOneWidget);

    // Tap Day 10 (inside range) -> range contracts to [5, 10]
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aug 5 – Aug 10 (6 days)'), findsOneWidget);
  });

  testWidgets('Elastic Range Picker: Scenario E tapping start or end unselects entire range leaving the other endpoint', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 12, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Select range [2, 8]
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dec 2 – Dec 8 (7 days)'), findsOneWidget);

    // Tap Day 8 (exact end) -> unselects entire range, leaving only Dec 2
    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dec 2 (1 day)'), findsOneWidget);

    // Re-select range [2, 8], then tap Day 2 (exact start) -> unselects entire range, leaving only Dec 8
    await tester.tap(find.text('8'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dec 2 – Dec 8 (7 days)'), findsOneWidget);

    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dec 8 (1 day)'), findsOneWidget);

    // Tapping a date before Dec 8 (Dec 4) selects [4, 8]
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dec 4 – Dec 8 (5 days)'), findsOneWidget);

    // Reset back to only Dec 8, then tapping a date after Dec 8 (Dec 12) selects [8, 12]
    await tester.tap(find.text('4'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dec 8 (1 day)'), findsOneWidget);

    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dec 8 – Dec 12 (5 days)'), findsOneWidget);
  });

  testWidgets('Saving period range writes DayLogs into StorageService', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 8, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Select range [12, 16]
    await tester.ensureVisible(find.text('12'));
    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('16'));
    await tester.tap(find.text('16'));
    await tester.pumpAndSettle();

    // Tap Save Period
    final saveButton = find.widgetWithText(CircaButton, 'Save Period');
    await tester.runAsync(() async {
      await tester.tap(saveButton);
      await Future.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();

    // Verify storage has logs for Aug 12 through Aug 16
    final startLog = storage.getLogForDate(DateTime(2026, 8, 12));
    expect(startLog, isNotNull);
    expect(startLog!.periodStarted, isTrue);
    expect(startLog.periodEnded, isFalse);

    final midLog = storage.getLogForDate(DateTime(2026, 8, 14));
    expect(midLog, isNotNull);
    expect(midLog!.bleedingFlowLevel, equals('Medium'));

    final endLog = storage.getLogForDate(DateTime(2026, 8, 16));
    expect(endLog, isNotNull);
    expect(endLog!.periodEnded, isTrue);
    expect(endLog.periodStarted, isFalse);
  });

  testWidgets('Editing existing period range (contracting from [10, 14] to [10, 13]) unlogs removed days and updates end', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // Pre-seed storage with period from Aug 10 to Aug 14 (5 days)
    await storage.seedFromOnboarding(UserProfile(
      cycleType: CycleType.periods,
      showFertility: true,
      lastPeriod: DateTime(2026, 8, 10),
      periodLengthInDays: 5,
    ));

    expect(storage.getLogForDate(DateTime(2026, 8, 14)), isNotNull);

    // Open bottom sheet - it should pre-populate with Aug 10 to Aug 14
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 8, 10),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Summary should show Aug 10 – Aug 14 (5 days)
    expect(find.textContaining('Aug 10 – Aug 14 (5 days)'), findsOneWidget);

    // Tap Day 13 to contract the range to [10, 13]
    await tester.ensureVisible(find.text('13'));
    await tester.tap(find.text('13'));
    await tester.pumpAndSettle();

    // Summary should now show Aug 10 – Aug 13 (4 days)
    expect(find.textContaining('Aug 10 – Aug 13 (4 days)'), findsOneWidget);

    // Tap Save Period
    final saveButton = find.widgetWithText(CircaButton, 'Save Period');
    await tester.runAsync(() async {
      await tester.tap(saveButton);
      await Future.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();

    // Verify Aug 10-13 are saved
    expect(storage.getLogForDate(DateTime(2026, 8, 10))!.periodStarted, isTrue);
    expect(storage.getLogForDate(DateTime(2026, 8, 13))!.periodEnded, isTrue);

    // Verify Aug 14 is completely unlogged / removed
    expect(storage.getLogForDate(DateTime(2026, 8, 14)), isNull);
  });

  testWidgets('Adding a new period in a different month (Sep 1-5) maintains previous period (Aug 10-14) as separate cycle', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // Pre-seed storage with period 1: Aug 10 to Aug 14 (5 days)
    await storage.seedFromOnboarding(UserProfile(
      cycleType: CycleType.periods,
      showFertility: true,
      lastPeriod: DateTime(2026, 8, 10),
      periodLengthInDays: 5,
    ));

    // Open bottom sheet in August
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 8, 10),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Verify August shows Aug 10 – Aug 14
    expect(find.textContaining('Aug 10 – Aug 14 (5 days)'), findsOneWidget);

    // Navigate to September using month right chevron
    final nextMonthButton = find.byIcon(Icons.chevron_right);
    await tester.tap(nextMonthButton);
    await tester.pumpAndSettle();

    // Verify September header
    expect(find.text('September 2026'), findsOneWidget);

    // In September, active range should be unselected initially
    expect(find.text('Tap dates to select your period start and end dates.'), findsOneWidget);

    // Tap Day 1 (Sep 1)
    await tester.ensureVisible(find.text('1').first);
    await tester.tap(find.text('1').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sep 1 (1 day)'), findsOneWidget);

    // Tap Day 5 (Sep 5)
    await tester.ensureVisible(find.text('5').first);
    await tester.tap(find.text('5').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sep 1 – Sep 5 (5 days)'), findsOneWidget);

    // Save period
    final saveButton = find.widgetWithText(CircaButton, 'Save Period');
    await tester.runAsync(() async {
      await tester.tap(saveButton);
      await Future.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();

    // Verify BOTH periods are intact in Storage
    // Period 1: Aug 10 to Aug 14
    expect(storage.getLogForDate(DateTime(2026, 8, 10))!.periodStarted, isTrue);
    expect(storage.getLogForDate(DateTime(2026, 8, 14))!.periodEnded, isTrue);

    // Period 2: Sep 1 to Sep 5
    expect(storage.getLogForDate(DateTime(2026, 9, 1))!.periodStarted, isTrue);
    expect(storage.getLogForDate(DateTime(2026, 9, 5))!.periodEnded, isTrue);

    // Verify intermediate dates (e.g. Aug 15 to Aug 31) are NOT period dates
    expect(storage.getLogForDate(DateTime(2026, 8, 20)), isNull);

    // Verify CycleExtractor extracts exactly 2 distinct cycles
    final allLogs = storage.getAllLogs();
    final cycles = CycleExtractor.extractCycles(allLogs);
    expect(cycles.length, 2);
    expect(cycles[0].startDate, DateTime(2026, 9, 1));
    expect(cycles[1].startDate, DateTime(2026, 8, 10));
  });

  testWidgets('Tapping an already-selected initialRangeStart date (even with non-midnight time) deselects it', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: DateTime(2026, 8, 10, 14, 30),
          initialRangeStart: DateTime(2026, 8, 10, 14, 30),
          returnRangeOnly: true,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aug 10 (1 day)'), findsOneWidget);

    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();

    expect(find.text('Tap dates to select your period start and end dates.'), findsOneWidget);
  });

  testWidgets('DateEntryScreen displays updated subtitle and calendar deselects selected date', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: DateEntryScreen(
        data: OnboardingData(
          lastPeriod: DateTime(2026, 8, 12, 9, 15),
          periodLengthInDays: 1,
        ),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(
      find.text('Select the start and end date of your last period; your best guess is also okay'),
      findsOneWidget,
    );

    // Open calendar bottom sheet
    await tester.tap(find.text('LAST PERIOD'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aug 12 (1 day)'), findsOneWidget);

    // Tapping the already-selected date deselects it
    await tester.tap(find.text('12'));
    await tester.pumpAndSettle();

    expect(find.text('Tap dates to select your period start and end dates.'), findsOneWidget);
  });
}


