import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/screens/home/cycle_home_screen.dart';
import 'package:circa_app/screens/track/symptoms_sub_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/utils/app_clock.dart';
import 'package:circa_app/utils/constants.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    AppClock.setFixedTime(DateTime(2026, 9, 5));
    tempDir = Directory.systemTemp.createTempSync('cycle_symptoms_test_');
    Hive.init(tempDir.path);
    storage = StorageService(boxSuffix: '_cs_test_${DateTime.now().microsecondsSinceEpoch}');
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

  testWidgets('Displays NOTHING LOGGED YET with dashed card when no symptoms are logged for the focused date', (tester) async {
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

    expect(find.text('SYMPTOMS'), findsOneWidget);
    expect(find.text('NOTHING LOGGED YET'), findsOneWidget);
    expect(find.text('Tap to note how today felt — energy, mood, cramps, anything.'), findsOneWidget);
    expect(find.byIcon(Icons.spa_outlined), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
  });

  testWidgets('Displays X SYMPTOMS LOGGED with apricot chips and edit button when symptoms exist', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final date = DateTime(2026, 9, 5);
    await storage.saveLog(DayLog(
      date: date,
      loggedAt: date,
      symptoms: {
        'Fatigue': 'Moderate',
        'Cramps': 'Mild',
        'Headaches': 'Moderate',
        'Bloating': 'Moderate',
        'Mood changes': 'Low',
      },
    ));

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 9, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('SYMPTOMS'), findsOneWidget);
    expect(find.text('5 SYMPTOMS LOGGED'), findsOneWidget);
    expect(find.byIcon(Icons.calendar_today_outlined), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);

    expect(find.text('Fatigue: Moderate'), findsOneWidget);
    expect(find.text('Cramps: Mild'), findsOneWidget);
    expect(find.text('Headaches: Moderate'), findsOneWidget);
    expect(find.text('Bloating: Moderate'), findsOneWidget);
    expect(find.text('Low mood'), findsOneWidget);
  });

  testWidgets('Shows downward hint animation for 2 seconds when symptoms card is not 100% visible', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 9, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Verify hint animation is visible
    expect(find.text('You can track symptoms below'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);

    // After 1 second, the hint is still visible
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('You can track symptoms below'), findsOneWidget);

    // After AppConstants.symptomsHintDuration, the hint disappears
    await tester.pump(AppConstants.symptomsHintDuration);
    await tester.pumpAndSettle();

    expect(find.text('You can track symptoms below'), findsNothing);
  });

  testWidgets('Does NOT show downward hint animation when symptoms card is 100% visible', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 9, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Since screen is tall (1400px), card is 100% visible so hint should not show
    expect(find.text('You can track symptoms below'), findsNothing);
  });

  testWidgets('Toggling a symptom on without selecting severity saves it and displays only the symptom name on CycleHomeScreen', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await storageService.init();
    final date = DateTime(2026, 9, 5);
    DayLog? poppedLog;

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () async {
              poppedLog = await Navigator.of(context).push<DayLog>(
                MaterialPageRoute(
                  builder: (_) => SymptomsSubScreen(
                    draft: DayLog(date: date, loggedAt: date),
                  ),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final nauseaTile = find.ancestor(
      of: find.text('Nausea'),
      matching: find.byType(ListTile),
    );
    await tester.scrollUntilVisible(nauseaTile, 200);
    final nauseaSwitch = find.descendant(
      of: nauseaTile,
      matching: find.byType(Switch),
    );
    await tester.tap(nauseaSwitch);
    await tester.pumpAndSettle();

    await tester.tap(find.text("Save today's log"));
    await tester.pumpAndSettle();

    expect(poppedLog, isNotNull);
    expect(poppedLog!.symptoms.containsKey('Nausea'), isTrue);
    expect(poppedLog!.symptoms['Nausea'], equals(''));

    await storage.saveLog(poppedLog!);

    await tester.pumpWidget(MaterialApp(
      home: CycleHomeScreen(
        data: OnboardingData(lastPeriod: DateTime(2026, 9, 1), periodLengthInDays: 4),
        storage: storage,
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('1 SYMPTOM LOGGED'), findsOneWidget);
    expect(find.text('Nausea'), findsOneWidget);
    expect(find.textContaining('Nausea:'), findsNothing);
  });
}
