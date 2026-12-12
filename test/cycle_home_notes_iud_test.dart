import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/screens/home/cycle_home_screen.dart';
import 'package:circa_app/screens/track/track_hub_screen.dart';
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
    AppClock.setFixedTime(DateTime(2026, 9, 5));
    tempDir = Directory.systemTemp.createTempSync('cycle_notes_iud_test_');
    Hive.init(tempDir.path);
    storage = StorageService(boxSuffix: '_notes_iud_test_${DateTime.now().microsecondsSinceEpoch}');
    await storage.init();
    await storage.saveProfile(UserProfile(
      cycleType: CycleType.periods,
      cycleLengthInDays: 28,
      periodLengthInDays: 4,
      lastPeriod: DateTime(2026, 9, 1),
      showFertility: true,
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

  testWidgets('Displays "No notes added" after SYMPTOMS when IUD is not selected', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 9, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('NOTES'), findsOneWidget);
    expect(find.text('No notes added'), findsOneWidget);
    expect(find.text('IUD added'), findsNothing);

    final symptomsY = tester.getTopLeft(find.text('SYMPTOMS')).dy;
    final notesY = tester.getTopLeft(find.text('NOTES')).dy;
    expect(notesY, greaterThan(symptomsY));
  });

  testWidgets('Displays "IUD added" on day with IUD and "No notes added" on other days', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await storage.saveLog(DayLog(
      date: DateTime(2026, 9, 5),
      loggedAt: DateTime(2026, 9, 5),
      contraceptionType: 'IUD',
    ));

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 9, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('NOTES'), findsOneWidget);
    expect(find.text('IUD added'), findsOneWidget);
    expect(find.text('No notes added'), findsNothing);

    // Switch to another day (Sep 4)
    await tester.tap(find.text('4').first);
    await tester.pumpAndSettle();

    expect(find.text('NOTES'), findsOneWidget);
    expect(find.text('No notes added'), findsOneWidget);
    expect(find.text('IUD added'), findsNothing);
  });

  testWidgets('Track -> IUD -> Save today\'s log reflects "IUD added" on CycleHomeScreen', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final data = OnboardingData(lastPeriod: DateTime(2026, 9, 1), periodLengthInDays: 4);

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: DateTime(2026, 9, 5),
        storage: storage,
        data: data,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Started contraception / IUD'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('IUD'));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Save today's log"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(CycleHomeScreen), findsOneWidget);
    expect(find.text('NOTES'), findsOneWidget);
    expect(find.text('IUD added'), findsOneWidget);
    expect(find.text('No notes added'), findsNothing);
  });

  testWidgets('Tapping notes widget opens autofocused TextField and saves note', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 9, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('No notes added'));
    await tester.pumpAndSettle();

    final textFieldFinder = find.byType(TextField);
    expect(textFieldFinder, findsOneWidget);
    final textField = tester.widget<TextField>(textFieldFinder);
    expect(textField.autofocus, isTrue);

    await tester.enterText(textFieldFinder, 'Feeling energized today');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Feeling energized today'), findsOneWidget);
    expect(find.textContaining('Note:'), findsNothing);
    expect(find.text('No notes added'), findsNothing);
    expect(storage.getLogForDate(DateTime(2026, 9, 5))?.notes, 'Feeling energized today');
  });
}
