import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/pregnancy_outcome.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/common/components.dart';
import 'package:circa_app/screens/onboarding/date_entry_screen.dart';
import 'package:circa_app/screens/settings/settings_screen.dart';
import 'package:circa_app/screens/track/med_track_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/theme/colors.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('circa_settings_test_');
    Hive.init(tempDir.path);
    storage = StorageService(boxSuffix: '_settings_test_${DateTime.now().microsecondsSinceEpoch}');
    await storage.init();
    await storage.saveProfile(
      UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: DateTime(2026, 8, 1),
        showFertility: true,
      ),
    );
  });

  tearDown(() async {
    Hive.resetAdapters();
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  testWidgets('SettingsScreen renders the 5 sections and their items', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    // 1. REMINDERS
    expect(find.text('REMINDERS'), findsOneWidget);
    expect(find.text('Next period'), findsOneWidget);
    expect(find.text('Fertile days'), findsOneWidget);
    expect(find.text('Medications'), findsOneWidget);
    expect(find.text('Appointments'), findsOneWidget);

    // 2. HOME SCREEN
    expect(find.text('HOME SCREEN'), findsOneWidget);
    expect(find.text('Fertile Days'), findsOneWidget);
    expect(find.text('Pregnancy tracking'), findsOneWidget);
    expect(find.text('Peri/Postmenopause'), findsOneWidget);
    expect(find.text('Pause period tracking'), findsOneWidget);

    // 3. PRIVACY AND DISCRETION
    expect(find.text('PRIVACY AND DISCRETION'), findsOneWidget);
    expect(find.text('App lock/Passcode'), findsOneWidget);
    expect(find.text('Stealth Mode'), findsOneWidget);

    // 4. YOUR DATA
    expect(find.text('YOUR DATA'), findsOneWidget);
    expect(find.text('Download all logs'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);
    expect(find.text('Delete my data and start fresh'), findsOneWidget);

    // 5. DONATE
    expect(find.text('Help Circa grow'), findsOneWidget);
    expect(find.text('Donate'), findsOneWidget);

    // 6. ABOUT & SUPPORT
    expect(find.text('ABOUT & SUPPORT'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Support & FAQ'), findsOneWidget);

    // Verify section vertical order
    final remindersY = tester.getTopLeft(find.text('REMINDERS')).dy;
    final homeScreenY = tester.getTopLeft(find.text('HOME SCREEN')).dy;
    final privacyY = tester.getTopLeft(find.text('PRIVACY AND DISCRETION')).dy;
    final yourDataY = tester.getTopLeft(find.text('YOUR DATA')).dy;
    final donateY = tester.getTopLeft(find.text('Help Circa grow')).dy;
    final aboutY = tester.getTopLeft(find.text('ABOUT & SUPPORT')).dy;

    expect(remindersY, lessThan(homeScreenY));
    expect(homeScreenY, lessThan(privacyY));
    expect(privacyY, lessThan(yourDataY));
    expect(yourDataY, lessThan(donateY));
    expect(donateY, lessThan(aboutY));
  });

  testWidgets('Home Screen toggles persist to StorageService', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    Future<void> toggleRow(String label) async {
      final row = find.ancestor(
        of: find.text(label),
        matching: find.byType(Row),
      );
      final sw = find.descendant(of: row.first, matching: find.byType(Switch));
      await tester.ensureVisible(sw);
      await tester.tap(sw);
      await tester.pumpAndSettle();
    }

    await toggleRow('Fertile Days');
    expect(storage.profile?.showFertility, isFalse);
    expect(storage.isFertilityVisible, isFalse);

    await toggleRow('Peri/Postmenopause');
    expect(storage.getSetting('periPostmenopause'), isTrue);

    await toggleRow('Pause period tracking');
    expect(storage.getSetting('pausePeriodTracking'), isTrue);
  });

  testWidgets('Non-bleeding non-pregnant Settings hides period/fertile items and shows Start period tracking + Contraception & Hormones', (tester) async {
    await tester.runAsync(() => storage.saveProfile(
      UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: false,
        showFertility: false,
      ),
    ));

    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    // 1. REMINDERS: Next period and Fertile days removed
    expect(find.text('REMINDERS'), findsOneWidget);
    expect(find.text('Next period'), findsNothing);
    expect(find.text('Fertile days'), findsNothing);
    expect(find.text('Medications'), findsOneWidget);
    expect(find.text('Appointments'), findsOneWidget);

    // 2. HOME SCREEN: Fertile Days and Pause period tracking removed; Start period tracking added
    expect(find.text('HOME SCREEN'), findsOneWidget);
    expect(find.text('Fertile Days'), findsNothing);
    expect(find.text('Pause period tracking'), findsNothing);
    expect(find.text('Start period tracking'), findsOneWidget);

    // 3. CONTRACEPTION & HORMONES subheading shown as a toggle list
    expect(find.text('CONTRACEPTION & HORMONES'), findsOneWidget);
    expect(find.text('Birth control pill'), findsOneWidget);
    expect(find.text('Testosterone'), findsOneWidget);
    expect(find.text('Default'), findsNothing);
    expect(find.text('Anchor date'), findsNothing);
    expect(find.text('Anchor interval'), findsNothing);

    Future<void> toggleRow(String label) async {
      final row = find.ancestor(
        of: find.text(label),
        matching: find.byType(Row),
      );
      final sw = find.descendant(of: row.first, matching: find.byType(Switch));
      await tester.ensureVisible(sw);
      await tester.tap(sw);
      await tester.pumpAndSettle();
    }

    // Toggle Birth control pill -> Default, Anchor date, Anchor interval appear under it
    await toggleRow('Birth control pill');
    expect(find.text('Default'), findsOneWidget);
    expect(find.text('Anchor date'), findsOneWidget);
    expect(find.text('Anchor interval'), findsOneWidget);
    expect(storage.profile?.anchor?['type'], 'Birth control pill');

    // Toggle Testosterone -> second set of Default, Anchor date, Anchor interval appear
    await toggleRow('Testosterone');
    expect(storage.profile?.hormones, containsAll(['Birth control pill', 'Testosterone']));
    expect(find.text('Default'), findsNWidgets(2));
    expect(find.text('Anchor date'), findsNWidgets(2));
    expect(find.text('Anchor interval'), findsNWidgets(2));

    // Tap Default under Testosterone to make Testosterone the default anchor
    final secondDefault = find.text('Default').last;
    await tester.ensureVisible(secondDefault);
    await tester.tap(secondDefault);
    await tester.pumpAndSettle();

    expect(storage.profile?.anchor?['type'], 'Testosterone');
    expect(storage.profile?.anchor?['interval'], 7);
  });

  testWidgets('Start period tracking shows Are you sure dialog and converts user while keeping logs intact', (tester) async {
    await tester.runAsync(() async {
      await storage.saveProfile(
        UserProfile(
          cycleType: CycleType.noPeriods,
          isPregnant: false,
          showFertility: false,
        ),
      );
      final existingLog = DayLog(
        date: DateTime(2026, 8, 10),
        loggedAt: DateTime(2026, 8, 10, 9, 0),
        symptoms: {'Fatigue': 'Moderate'},
        notes: 'Keep me intact',
      );
      await storage.saveLog(existingLog);
    });

    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    final row = find.ancestor(
      of: find.text('Start period tracking'),
      matching: find.byType(Row),
    );
    final sw = find.descendant(of: row.first, matching: find.byType(Switch));
    await tester.ensureVisible(sw);
    await tester.tap(sw);
    await tester.pumpAndSettle();

    expect(find.text('Are you sure?'), findsOneWidget);

    // Cancel keeps user in noPeriods
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(storage.profile?.cycleType, CycleType.noPeriods);

    // Toggle again and confirm Yes
    await tester.tap(sw);
    await tester.pumpAndSettle();
    expect(find.text('Are you sure?'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(storage.profile?.cycleType, CycleType.periods);
    expect(storage.profile?.isPregnant, isFalse);
    final preserved = storage.getLogForDate(DateTime(2026, 8, 10));
    expect(preserved, isNotNull);
    expect(preserved!.symptoms, {'Fatigue': 'Moderate'});
    expect(preserved.notes, 'Keep me intact');
    expect(find.byType(DateEntryScreen), findsOneWidget);
  });

  testWidgets('Anchor interval < 7 shows non-blocking helper notice, hides at >= 7, and Medication Tracker link opens MedTrackScreen', (tester) async {
    await tester.runAsync(() => storage.saveProfile(
      UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: false,
        showFertility: false,
        hormones: const ['Testosterone'],
        anchor: {
          'type': 'Testosterone',
          'date': DateTime(2026, 8, 1).toIso8601String(),
          'interval': 7,
          'isDefaultInterval': true,
        },
      ),
    ));

    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Anchor interval'));
    await tester.tap(find.text('Anchor interval'));
    await tester.pumpAndSettle();

    // At 7 days, notice is hidden
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsNothing,
    );

    // Step down to 6 -> notice appears
    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsOneWidget,
    );

    // Step back up to 7 -> notice disappears
    await tester.tap(find.byIcon(Icons.add_circle_outline));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsNothing,
    );

    // Enter 3 days and save -> allowed (not blocked)
    await tester.enterText(find.byType(TextField).last, '3');
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Intervals shorter than 7 days may make cycle trends harder to read.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
    expect(storage.profile?.anchor?['interval'], 3);

    // Re-open (interval is 3 < 7) and tap "Medication Tracker" link -> opens MedTrackScreen
    await tester.ensureVisible(find.text('Anchor interval'));
    await tester.tap(find.text('Anchor interval'));
    await tester.pumpAndSettle();

    final richTextFinder = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('Medication Tracker'),
    );
    expect(richTextFinder, findsOneWidget);

    // Tap near the end where "Medication Tracker" is rendered
    final box = tester.renderObject<RenderBox>(richTextFinder);
    final topLeft = box.localToGlobal(Offset.zero);
    await tester.tapAt(Offset(topLeft.dx + box.size.width * 0.6, topLeft.dy + box.size.height * 0.85));
    await tester.pumpAndSettle();

    expect(find.byType(MedTrackScreen), findsOneWidget);
  });

  testWidgets('Pregnancy ending options show only after toggling Pregnancy tracking OFF from an ON state, text-only, with soft confirmation', (tester) async {
    // 1. When isPregnant is false (Pregnancy tracking OFF), options are hidden
    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Baby arrived'), findsNothing);
    expect(find.text("I'm no longer pregnant"), findsNothing);

    // 2. When isPregnant is true (Pregnancy tracking starts ON), options remain hidden until toggled OFF
    await tester.runAsync(() => storage.saveProfile(
      UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: true,
        lastPeriod: DateTime(2026, 6, 1),
        showFertility: false,
      ),
    ));

    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Baby arrived'), findsNothing);
    expect(find.text("I'm no longer pregnant"), findsNothing);

    // Toggling Pregnancy tracking OFF reveals both text-only cards
    final pregRow = find.ancestor(
      of: find.text('Pregnancy tracking'),
      matching: find.byType(Row),
    );
    final pregSwitch = find.descendant(of: pregRow.first, matching: find.byType(Switch));
    await tester.ensureVisible(pregSwitch);
    await tester.tap(pregSwitch);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Baby arrived'));
    expect(find.text('Baby arrived'), findsOneWidget);
    expect(find.text('Move into gentle postpartum tracking'), findsOneWidget);
    expect(find.text("I'm no longer pregnant"), findsOneWidget);
    expect(find.text("We'll switch to a calm recovery mode, at your pace"), findsOneWidget);

    // No leading icons on either card (only trailing chevron)
    expect(find.byIcon(Icons.child_care), findsNothing);
    expect(find.byIcon(Icons.favorite_border), findsNothing);
    final cards = find.byType(CircaChoiceCard);
    expect(cards, findsNWidgets(2));
    for (final cardFinder in [cards.at(0), cards.at(1)]) {
      expect(find.descendant(of: cardFinder, matching: find.byType(Icon)), findsOneWidget);
      expect(
        find.descendant(of: cardFinder, matching: find.byIcon(Icons.chevron_right_rounded)),
        findsOneWidget,
      );
    }

    // Toggling back ON hides them again
    await tester.ensureVisible(pregSwitch);
    await tester.tap(pregSwitch);
    await tester.pumpAndSettle();
    expect(find.text('Baby arrived'), findsNothing);
    expect(find.text("I'm no longer pregnant"), findsNothing);

    // Toggle OFF again to test confirmation flow
    await tester.tap(pregSwitch);
    await tester.pumpAndSettle();
    expect(find.text('Baby arrived'), findsOneWidget);
    expect(find.text("I'm no longer pregnant"), findsOneWidget);

    // Tapping "Baby arrived" opens calm confirmation dialog; Cancel keeps pregnancy active
    await tester.ensureVisible(find.text('Baby arrived'));
    await tester.tap(find.text('Baby arrived'));
    await tester.pumpAndSettle();

    final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
    expect(dialog.backgroundColor, CircaColors.warmCream);
    expect(find.text('Switch to postpartum tracking?'), findsOneWidget);
    expect(find.textContaining('past logs will remain safe and untouched'), findsOneWidget);

    final confirmBtn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Confirm'),
    );
    expect(
      confirmBtn.style?.backgroundColor?.resolve({}),
      CircaColors.brandSage,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(storage.profile?.isPregnant, isTrue);
    expect(storage.profile?.pregnancyOutcome, isNull);

    // Confirming "I'm no longer pregnant" switches to recovery mode
    await tester.ensureVisible(find.text("I'm no longer pregnant"));
    await tester.tap(find.text("I'm no longer pregnant"));
    await tester.pumpAndSettle();

    expect(find.text('Switch to recovery mode?'), findsOneWidget);
    expect(find.textContaining('past logs will remain safe and untouched'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Confirm'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(storage.profile?.isPregnant, isFalse);
    expect(storage.profile?.pregnancyOutcome, PregnancyOutcome.recovery);
  });

  testWidgets('Confirming Baby arrived switches profile to postpartum mode', (tester) async {
    await tester.runAsync(() => storage.saveProfile(
      UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: true,
        lastPeriod: DateTime(2026, 6, 1),
        showFertility: false,
      ),
    ));

    await tester.pumpWidget(MaterialApp(
      home: SettingsScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    final pregRow = find.ancestor(
      of: find.text('Pregnancy tracking'),
      matching: find.byType(Row),
    );
    final pregSwitch = find.descendant(of: pregRow.first, matching: find.byType(Switch));
    await tester.ensureVisible(pregSwitch);
    await tester.tap(pregSwitch);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Baby arrived'));
    await tester.tap(find.text('Baby arrived'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Confirm'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(storage.profile?.isPregnant, isFalse);
    expect(storage.profile?.pregnancyOutcome, PregnancyOutcome.postpartum);
  });
}
