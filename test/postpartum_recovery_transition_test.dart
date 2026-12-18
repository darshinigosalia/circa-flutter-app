import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/pregnancy_outcome.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/home/cycle_home_screen.dart';
import 'package:circa_app/screens/home/postpartum_home_screen.dart';
import 'package:circa_app/screens/home/recovery_check_in_card.dart';
import 'package:circa_app/screens/home/recovery_home_screen.dart';
import 'package:circa_app/screens/settings/settings_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/theme/colors.dart';
import 'package:circa_app/utils/app_clock.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    AppClock.setFixedTime(DateTime(2026, 9, 15, 10, 0));
    tempDir = Directory.systemTemp.createTempSync('circa_transition_test_');
    Hive.init(tempDir.path);
    storage = StorageService(boxSuffix: '_transition_test_${DateTime.now().microsecondsSinceEpoch}');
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

  test('UserProfile serializes and copies recoveryStartedAt', () {
    final started = DateTime(2026, 8, 1, 9, 30);
    final profile = UserProfile(
      cycleType: CycleType.noPeriods,
      showFertility: false,
      pregnancyOutcome: PregnancyOutcome.postpartum,
      recoveryStartedAt: started,
    );

    final roundTripped = UserProfile.fromJson(profile.toJson());
    expect(roundTripped.recoveryStartedAt, started);

    final cleared = roundTripped.copyWith(pregnancyOutcome: null, recoveryStartedAt: null);
    expect(cleared.pregnancyOutcome, isNull);
    expect(cleared.recoveryStartedAt, isNull);
  });

  test('shouldShowRecoveryCheckIn respects 30-day threshold and mode', () {
    final start = DateTime(2026, 8, 1, 12, 0);

    // Outside postpartum/recovery mode: never shown
    final normalProfile = UserProfile(
      cycleType: CycleType.periods,
      showFertility: false,
      recoveryStartedAt: start,
    );
    expect(shouldShowRecoveryCheckIn(normalProfile, DateTime(2026, 9, 15)), isFalse);

    // Day 29: not yet 30 days
    final day29Profile = UserProfile(
      cycleType: CycleType.noPeriods,
      showFertility: false,
      pregnancyOutcome: PregnancyOutcome.postpartum,
      recoveryStartedAt: start,
    );
    expect(shouldShowRecoveryCheckIn(day29Profile, DateTime(2026, 8, 30)), isFalse);

    // Day 30: shown
    expect(shouldShowRecoveryCheckIn(day29Profile, DateTime(2026, 8, 31)), isTrue);
  });

  testWidgets('Settings hides Resume period tracking toggle outside postpartum/recovery mode', (tester) async {
    await tester.runAsync(() => storage.saveProfile(
      UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: DateTime(2026, 8, 1),
        showFertility: true,
      ),
    ));

    await tester.pumpWidget(MaterialApp(home: SettingsScreen(storage: storage)));
    await tester.pumpAndSettle();
    expect(find.text('Resume period tracking'), findsNothing);
  });

  testWidgets('Settings shows Resume period tracking toggle in postpartum mode and keeps fertility OFF on switch', (tester) async {
    await tester.runAsync(() => storage.saveProfile(
      UserProfile(
        cycleType: CycleType.noPeriods,
        lastPeriod: DateTime(2026, 5, 1),
        showFertility: true,
        pregnancyOutcome: PregnancyOutcome.postpartum,
        recoveryStartedAt: DateTime(2026, 8, 1),
      ),
    ));

    await tester.pumpWidget(MaterialApp(home: SettingsScreen(storage: storage)));
    await tester.pumpAndSettle();

    expect(find.text('Resume period tracking'), findsOneWidget);

    final row = find.ancestor(
      of: find.text('Resume period tracking'),
      matching: find.byType(Row),
    );
    final sw = find.descendant(of: row.first, matching: find.byType(Switch));
    await tester.ensureVisible(sw);
    await tester.tap(sw);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(storage.profile?.cycleType, CycleType.periods);
    expect(storage.profile?.pregnancyOutcome, isNull);
    expect(storage.profile?.recoveryStartedAt, isNull);
    expect(storage.profile?.showFertility, isFalse);
    expect(storage.isFertilityVisible, isFalse);
    expect(find.byType(CycleHomeScreen), findsOneWidget);
    // Fertile Days prediction card should not appear automatically
    expect(find.text('Fertile Days'), findsNothing);
  });

  testWidgets('PostpartumHomeScreen shows 1-month check-in card at >= 30 days, Need more time snoozes, and Switch to cycle tracking switches with fertility OFF', (tester) async {
    // 1. Before 30 days (15 days ago) -> card hidden
    await tester.runAsync(() => storage.saveProfile(
      UserProfile(
        cycleType: CycleType.noPeriods,
        lastPeriod: DateTime(2026, 5, 1),
        showFertility: true,
        pregnancyOutcome: PregnancyOutcome.postpartum,
        recoveryStartedAt: DateTime(2026, 8, 31),
      ),
    ));

    await tester.pumpWidget(MaterialApp(home: PostpartumHomeScreen(storage: storage)));
    await tester.pumpAndSettle();

    expect(find.byType(RecoveryCheckInCard), findsNothing);

    // 2. At >= 30 days (45 days ago) -> card shown with calm palette
    await tester.runAsync(() => storage.saveProfile(
      UserProfile(
        cycleType: CycleType.noPeriods,
        lastPeriod: DateTime(2026, 5, 1),
        showFertility: true,
        pregnancyOutcome: PregnancyOutcome.postpartum,
        recoveryStartedAt: DateTime(2026, 8, 1),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(RecoveryCheckInCard), findsOneWidget);
    expect(
      find.text('Ready to switch back to cycle tracking, or would you like more time to recover?'),
      findsOneWidget,
    );

    final switchBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Switch to cycle tracking'),
    );
    expect(switchBtn.style?.backgroundColor?.resolve({}), CircaColors.brandSage);

    // 3. Tap "Need more time" -> snoozes for 30 days and hides card
    await tester.ensureVisible(find.text('Need more time'));
    await tester.tap(find.text('Need more time'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.byType(RecoveryCheckInCard), findsNothing);
    expect(storage.profile?.recoveryStartedAt, AppClock.now());
    expect(storage.profile?.pregnancyOutcome, PregnancyOutcome.postpartum);

    // 4. Advance 30 days -> card reappears on RecoveryHomeScreen, tap "Switch to cycle tracking"
    AppClock.setFixedTime(DateTime(2026, 10, 16, 10, 0));
    await tester.runAsync(() => storage.saveProfile(
      storage.profile!.copyWith(pregnancyOutcome: PregnancyOutcome.recovery),
    ));
    await tester.pumpWidget(MaterialApp(home: RecoveryHomeScreen(storage: storage)));
    await tester.pumpAndSettle();

    expect(find.byType(RecoveryCheckInCard), findsOneWidget);

    await tester.ensureVisible(find.text('Switch to cycle tracking'));
    await tester.tap(find.text('Switch to cycle tracking'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(storage.profile?.cycleType, CycleType.periods);
    expect(storage.profile?.pregnancyOutcome, isNull);
    expect(storage.profile?.recoveryStartedAt, isNull);
    expect(storage.profile?.showFertility, isFalse);
    expect(find.byType(CycleHomeScreen), findsOneWidget);
    expect(find.text('Fertile Days'), findsNothing);
  });
}
