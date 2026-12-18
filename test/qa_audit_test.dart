import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/medication.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/models/pregnancy_outcome.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/charts/chart_tracker_models.dart';
import 'package:circa_app/screens/home/cycle_home_screen.dart';
import 'package:circa_app/screens/home/home_tracking_screen.dart';
import 'package:circa_app/screens/home/postpartum_home_screen.dart';
import 'package:circa_app/screens/home/pregnancy_home_screen.dart';
import 'package:circa_app/screens/home/recovery_check_in_card.dart';
import 'package:circa_app/screens/home/recovery_home_screen.dart';
import 'package:circa_app/screens/home/unknown_period_home_screen.dart';
import 'package:circa_app/screens/settings/settings_screen.dart';
import 'package:circa_app/screens/track/med_track_screen.dart';
import 'package:circa_app/screens/track/track_hub_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/theme/colors.dart';
import 'package:circa_app/utils/app_clock.dart';
import 'package:circa_app/utils/cycle_math.dart';
import 'package:circa_app/utils/route_resolver.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;
  late String boxSuffix;

  setUpAll(() {
    runZonedGuarded(() {
      CircaColors.eyebrow;
    }, (_, __) {});
  });

  setUp(() async {
    AppClock.reset();
    tempDir = Directory.systemTemp.createTempSync('circa_qa_audit_');
    Hive.init(tempDir.path);
    boxSuffix = '_qa_${DateTime.now().microsecondsSinceEpoch}';
    storage = StorageService(boxSuffix: boxSuffix);
    await storage.init();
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

  group('1. CycleMath.getAnchorStatus & RouteResolver Edge Cases', () {
    test('getAnchorStatus handles same day, future anchor, interval=1, and leap year', () {
      final anchor = DateTime(2024, 2, 28);

      // Same day as anchor -> Day 1, next in interval days
      final sameDay = CycleMath.getAnchorStatus(anchor, 7, DateTime(2024, 2, 28));
      expect(sameDay.dayInInterval, 1);
      expect(sameDay.daysUntilNext, 7);
      expect(sameDay.nextAnchorDate, DateTime(2024, 3, 6));

      // Leap year boundary (2024-02-29 is Day 2)
      final leapDay = CycleMath.getAnchorStatus(anchor, 7, DateTime(2024, 2, 29));
      expect(leapDay.dayInInterval, 2);
      expect(leapDay.daysUntilNext, 6);

      // Future anchor date (1 day before anchor with interval 7 -> Day 7, next in 1d)
      final beforeAnchor = CycleMath.getAnchorStatus(anchor, 7, DateTime(2024, 2, 27));
      expect(beforeAnchor.dayInInterval, 7);
      expect(beforeAnchor.daysUntilNext, 1);
      expect(beforeAnchor.nextAnchorDate, DateTime(2024, 2, 28));

      // Interval of 1 -> always Day 1, next in 1d
      final intervalOne = CycleMath.getAnchorStatus(anchor, 1, DateTime(2024, 3, 15));
      expect(intervalOne.dayInInterval, 1);
      expect(intervalOne.daysUntilNext, 1);
      expect(intervalOne.nextAnchorDate, DateTime(2024, 3, 16));
    });

    test('resolveHome routes pregnant + hasUnknownLastPeriod to UnknownPeriodHomeScreen', () {
      final profile = UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: true,
        lastPeriod: null,
        hasUnknownLastPeriod: true,
        showFertility: false,
      );
      final home = resolveHome(profile, storage);
      expect(home, isA<UnknownPeriodHomeScreen>());
    });
  });

  group('2. Mode Switching, Recovery Check-in & Conditional Visibility', () {
    test('shouldShowRecoveryCheckIn respects 30-day threshold', () {
      final start = DateTime(2026, 1, 1);
      final profile = UserProfile(
        cycleType: CycleType.noPeriods,
        showFertility: false,
        pregnancyOutcome: PregnancyOutcome.recovery,
        recoveryStartedAt: start,
      );

      expect(shouldShowRecoveryCheckIn(profile, DateTime(2026, 1, 30)), isFalse);
      expect(shouldShowRecoveryCheckIn(profile, DateTime(2026, 1, 31)), isTrue);
    });

    testWidgets('RecoveryCheckInCard switches to cycle with showFertility=false and snoozes', (tester) async {
      AppClock.setFixedTime(DateTime(2026, 2, 15));
      final profile = UserProfile(
        cycleType: CycleType.noPeriods,
        lastPeriod: null,
        hasUnknownLastPeriod: true,
        showFertility: true,
        pregnancyOutcome: PregnancyOutcome.postpartum,
        recoveryStartedAt: DateTime(2026, 1, 1),
      );
      await tester.runAsync(() => storage.saveProfile(profile));

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RecoveryCheckInCard(storage: storage, profile: profile),
        ),
      ));

      // Snooze ("Need more time") updates recoveryStartedAt to today
      await tester.tap(find.text('Need more time'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(storage.profile!.recoveryStartedAt, DateTime(2026, 2, 15));
      expect(shouldShowRecoveryCheckIn(storage.profile!, DateTime(2026, 2, 15)), isFalse);

      // Switch to cycle tracking keeps showFertility OFF
      await tester.tap(find.text('Switch to cycle tracking'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(storage.profile!.cycleType, CycleType.periods);
      expect(storage.profile!.pregnancyOutcome, isNull);
      expect(storage.profile!.recoveryStartedAt, isNull);
      expect(storage.profile!.showFertility, isFalse);
    });

    testWidgets('Settings hides Anchor interval for cycle users and shows for non-bleeding', (tester) async {
      await tester.runAsync(() => storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: DateTime(2026, 8, 1),
        showFertility: true,
      )));

      await tester.pumpWidget(MaterialApp(home: SettingsScreen(storage: storage)));
      expect(find.text('Anchor interval'), findsNothing);
      expect(find.text('Baby arrived'), findsNothing);
      expect(find.text("I'm no longer pregnant"), findsNothing);

      // Switch to non-bleeding with hormone
      await tester.runAsync(() => storage.saveProfile(UserProfile(
        cycleType: CycleType.noPeriods,
        showFertility: false,
        hormones: const ['Testosterone'],
        anchor: {
          'type': 'Testosterone',
          'date': DateTime(2026, 8, 1).toIso8601String(),
          'interval': 7,
          'isDefaultInterval': true,
        },
      )));

      await tester.pumpWidget(MaterialApp(home: SettingsScreen(key: UniqueKey(), storage: storage)));
      expect(find.text('Anchor interval'), findsOneWidget);
    });

    testWidgets('Settings switching from postpartum to pregnancy clears pregnancyOutcome', (tester) async {
      AppClock.setFixedTime(DateTime(2026, 6, 1));
      await tester.runAsync(() => storage.saveProfile(UserProfile(
        cycleType: CycleType.noPeriods,
        lastPeriod: DateTime(2025, 10, 1),
        showFertility: false,
        pregnancyOutcome: PregnancyOutcome.postpartum,
        recoveryStartedAt: DateTime(2026, 5, 1),
      )));

      await tester.pumpWidget(MaterialApp(home: SettingsScreen(storage: storage)));

      // Toggle Pregnancy tracking ON (Switch in _buildToggleRow)
      final pregnancyRow = find.ancestor(
        of: find.text('Pregnancy tracking'),
        matching: find.byType(Row),
      ).first;
      final switchWidget = find.descendant(of: pregnancyRow, matching: find.byType(Switch));
      await tester.ensureVisible(switchWidget);
      await tester.tap(switchWidget);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Pick date
      await tester.tap(find.text('Select date'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('OK'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Tap Switch to pregnancy mode
      final switchBtn = find.text('Switch to pregnancy mode');
      await tester.ensureVisible(switchBtn);
      await tester.tap(switchBtn);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(storage.profile!.isPregnant, isTrue);
      expect(storage.profile!.pregnancyOutcome, isNull);
      expect(storage.profile!.recoveryStartedAt, isNull);
      expect(find.byType(PregnancyHomeScreen), findsOneWidget);
    });

    testWidgets('Settings syncs profile.anchor[\'type\'] when editing Other hormone text', (tester) async {
      await tester.runAsync(() => storage.saveProfile(UserProfile(
        cycleType: CycleType.noPeriods,
        showFertility: false,
      )));

      await tester.pumpWidget(MaterialApp(home: SettingsScreen(storage: storage)));

      // Toggle "Other" ON
      final otherRow = find.ancestor(
        of: find.text('Other'),
        matching: find.byType(Row),
      ).first;
      final otherSwitch = find.descendant(of: otherRow, matching: find.byType(Switch));
      await tester.ensureVisible(otherSwitch);
      await tester.tap(otherSwitch);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();

      expect(storage.profile!.anchor?['type'], 'Other');
      expect(find.byIcon(Icons.check_box), findsOneWidget);

      // Type custom hormone name
      final otherField = find.widgetWithText(TextField, 'Enter details');
      await tester.ensureVisible(otherField);
      await tester.enterText(otherField, 'Estrogen gel');
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();

      expect(storage.profile!.hormones, contains('Other: Estrogen gel'));
      expect(storage.profile!.anchor?['type'], 'Other: Estrogen gel');
      expect(find.byIcon(Icons.check_box), findsOneWidget);
    });
  });

  group('3. TrackHub & Charts Filtering', () {
    test('ChartTrackerRegistry replaces bleeding_flow with selected hormones for non-bleeding users', () {
      final profile = UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: false,
        showFertility: false,
        hormones: const ['Birth control pill', 'Testosterone'],
      );
      final trackers = ChartTrackerRegistry.trackersForMode(ChartMode.cycle, profile: profile);
      final ids = trackers.map((t) => t.id).toSet();

      expect(ids.contains('bleeding_flow'), isFalse);
      expect(ids.contains('feeding'), isFalse);
      expect(trackers.where((t) => t.label == 'Birth control pill').length, 1);
      expect(trackers.where((t) => t.label == 'Testosterone').length, 1);
    });

    testWidgets('TrackHub hides BBT/intercourse/contraception for non-bleeding and scopes logs by date', (tester) async {
      AppClock.setFixedTime(DateTime(2026, 9, 10));
      await tester.runAsync(() => storage.saveProfile(UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: false,
        showFertility: false,
      )));
      await tester.runAsync(() => storage.saveLog(DayLog(
        date: DateTime(2026, 9, 10),
        loggedAt: DateTime(2026, 9, 10),
        notes: 'Today note',
      )));

      await tester.pumpWidget(MaterialApp(
        home: TrackHubScreen(
          date: DateTime(2026, 9, 9),
          storage: storage,
          data: OnboardingData(cycleType: CycleType.noPeriods),
        ),
      ));

      expect(find.text('Basal Body Temp'), findsNothing);
      expect(find.text('Log intercourse'), findsNothing);
      expect(find.text('Started contraception / IUD'), findsNothing);

      // Top-right check icon should be disabled when clean
      final checkBtn = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.check));
      expect(checkBtn.onPressed, isNull);

      // Enter note for Sep 9
      await tester.enterText(find.byType(TextField), 'Yesterday note');
      await tester.pump();

      final checkBtnDirty = tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.check));
      expect(checkBtnDirty.onPressed, isNotNull);

      await tester.tap(find.widgetWithIcon(IconButton, Icons.check));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Today's log remains untouched
      expect(storage.getLogForDate(DateTime(2026, 9, 10))?.notes, 'Today note');
      expect(storage.getLogForDate(DateTime(2026, 9, 9))?.notes, 'Yesterday note');
    });
  });

  group('4. Medications 12:00 AM/PM & Edit Mode Empty State', () {
    test('Medication.formatTimeString handles 12:00 AM, 12:00 PM, and midnight wrap', () {
      expect(Medication.formatTimeString('00:00'), '12:00 AM');
      expect(Medication.formatTimeString('12:00'), '12:00 PM');
      expect(Medication.formatTimeString('00:05', subtractMinutes: 15), '11:50 PM');
    });

    testWidgets('Deleting last medication exits edit mode cleanly', (tester) async {
      await tester.runAsync(() => storage.saveProfile(UserProfile(cycleType: CycleType.noPeriods, showFertility: false)));
      await tester.runAsync(() => storage.saveMedication(Medication(
        id: 'med1',
        name: 'Vitamin D',
        frequency: 'everyday',
        times: const ['08:00'],
      )));

      await tester.pumpWidget(MaterialApp(home: MedTrackScreen(storage: storage)));
      expect(find.text('Vitamin D'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pump();
      expect(find.byTooltip('Remove Vitamin D'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove Vitamin D'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(storage.getAllMedications(), isEmpty);
      expect(find.text('Nothing here yet. Add a medication or appointment below.'), findsOneWidget);
      // Edit mode exited -> check icon gone
      expect(find.byIcon(Icons.check_rounded), findsNothing);
    });
  });

  group('5. Persistence Across Simulated App Relaunch for Every Persona', () {
    Future<StorageService> relaunch() async {
      final reloaded = StorageService(boxSuffix: boxSuffix);
      await reloaded.init();
      return reloaded;
    }

    test('Cycle persona persists and resolves to CycleHomeScreen', () async {
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: DateTime(2026, 8, 1),
        showFertility: true,
      ));
      final reloaded = await relaunch();
      expect(resolveHome(reloaded.profile, reloaded), isA<CycleHomeScreen>());
    });

    test('Unknown last period persona persists and resolves to UnknownPeriodHomeScreen', () async {
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: null,
        hasUnknownLastPeriod: true,
        showFertility: false,
      ));
      final reloaded = await relaunch();
      expect(resolveHome(reloaded.profile, reloaded), isA<UnknownPeriodHomeScreen>());
    });

    test('Non-bleeding default & custom interval persist and resolve to HomeTrackingScreen', () async {
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.noPeriods,
        showFertility: false,
        anchor: {
          'type': 'Shot day',
          'date': DateTime(2026, 8, 1).toIso8601String(),
          'interval': 5,
          'isDefaultInterval': false,
        },
      ));
      final reloaded = await relaunch();
      expect(resolveHome(reloaded.profile, reloaded), isA<HomeTrackingScreen>());
      expect(reloaded.profile!.anchor!['interval'], 5);
      expect(reloaded.profile!.anchor!['isDefaultInterval'], false);
    });

    test('StorageService.saveLog preserves custom periodLengthInDays when < 3 cycles exist', () async {
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: DateTime(2026, 8, 1),
        periodLengthInDays: 6,
        showFertility: true,
      ));
      await storage.saveLog(DayLog(
        date: DateTime(2026, 8, 10),
        loggedAt: DateTime(2026, 8, 10),
        notes: 'Symptom only',
      ));
      expect(storage.profile!.periodLengthInDays, 6);
    });

    test('StorageService.init skips corrupted JSON records without crashing', () async {
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: DateTime(2026, 8, 1),
        showFertility: false,
      ));
      await storage.saveLog(DayLog(
        date: DateTime(2026, 8, 2),
        loggedAt: DateTime(2026, 8, 2),
        notes: 'Valid log',
      ));

      // Inject corrupted JSON directly into the Hive logs box
      final logsBox = Hive.box<String>('logs$boxSuffix');
      await logsBox.put('2026-08-03', '{corrupted_json');

      final reloaded = await relaunch();
      expect(reloaded.profile, isNotNull);
      expect(reloaded.getLogForDate(DateTime(2026, 8, 2))?.notes, 'Valid log');
      expect(reloaded.getLogForDate(DateTime(2026, 8, 3)), isNull);
    });

    test('Pregnant, postpartum, and recovery personas persist and resolve to correct Home', () async {
      await storage.saveProfile(UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: true,
        lastPeriod: DateTime(2026, 5, 1),
        showFertility: false,
      ));
      var reloaded = await relaunch();
      expect(resolveHome(reloaded.profile, reloaded), isA<PregnancyHomeScreen>());

      await storage.saveProfile(reloaded.profile!.copyWith(
        isPregnant: false,
        pregnancyOutcome: PregnancyOutcome.postpartum,
        recoveryStartedAt: DateTime(2026, 8, 1),
      ));
      reloaded = await relaunch();
      expect(resolveHome(reloaded.profile, reloaded), isA<PostpartumHomeScreen>());

      await storage.saveProfile(reloaded.profile!.copyWith(
        isPregnant: false,
        pregnancyOutcome: PregnancyOutcome.recovery,
        recoveryStartedAt: DateTime(2026, 8, 1),
      ));
      reloaded = await relaunch();
      expect(resolveHome(reloaded.profile, reloaded), isA<RecoveryHomeScreen>());
    });
  });
}
