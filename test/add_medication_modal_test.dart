import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/appointment.dart';
import 'package:circa_app/models/medication.dart';
import 'package:circa_app/screens/track/add_medication_modal.dart';
import 'package:circa_app/screens/track/med_track_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/theme/colors.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    tempDir = Directory.systemTemp.createTempSync('circa_med_modal_test_');
    Hive.init(tempDir.path);
  });

  setUp(() async {
    storage = StorageService(
      boxSuffix: '_med_test_${DateTime.now().microsecondsSinceEpoch}',
    );
    await storage.init();
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  testWidgets('TIMES is interactive when Reminder is OFF and hidden for As Needed', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddMedicationModal(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Amount section is visible
    expect(find.text('AMOUNT'), findsOneWidget);
    expect(find.text('e.g., 1 tablet or 500 mg'), findsOneWidget);
    expect(find.text('DOSAGE'), findsNothing);
    expect(find.text('Dose per intake'), findsNothing);
    expect(find.text('Total daily dosage (optional)'), findsNothing);

    // TIMES is visible even when Reminder is OFF, and REMINDER TIMING is hidden
    expect(find.text('TIMES'), findsOneWidget);
    expect(find.text('Add another time'), findsOneWidget);
    expect(find.text('REMINDER TIMING'), findsNothing);

    // Can add another time even with Reminder OFF
    await tester.ensureVisible(find.text('Add another time'));
    await tester.tap(find.text('Add another time'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.remove_circle_outline), findsNWidgets(2));

    // Selecting As Needed hides TIMES
    await tester.ensureVisible(find.text('As Needed'));
    await tester.tap(find.text('As Needed'));
    await tester.pumpAndSettle();
    expect(find.text('TIMES'), findsNothing);

    // Switching back to Everyday restores TIMES
    await tester.ensureVisible(find.text('Everyday'));
    await tester.tap(find.text('Everyday'));
    await tester.pumpAndSettle();
    expect(find.text('TIMES'), findsOneWidget);
  });

  testWidgets('Reminder timing options calculate offset and persist all fields', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddMedicationModal(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Enter name and dosage
    await tester.enterText(
      find.widgetWithText(TextField, 'Medication name'),
      'Ibuprofen',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'e.g., 1 tablet or 500 mg',
      ),
      '500 mg',
    );

    // Select Specific Days: W and Th
    await tester.ensureVisible(find.text('Specific Days'));
    await tester.tap(find.text('Specific Days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('W'));
    await tester.tap(find.text('Th'));
    await tester.pumpAndSettle();

    // Turn Reminder ON
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('REMINDER TIMING'), findsOneWidget);
    expect(find.text('At scheduled time'), findsOneWidget);
    expect(find.text('Minutes before'), findsOneWidget);
    expect(find.text('Notifies at 8:00 AM'), findsOneWidget);

    // Select Minutes before -> default 15m -> preview 8:00 AM → 7:45 AM
    await tester.ensureVisible(find.text('Minutes before'));
    await tester.tap(find.text('Minutes before'));
    await tester.pumpAndSettle();

    expect(find.text('5m'), findsOneWidget);
    expect(find.text('10m'), findsOneWidget);
    expect(find.text('15m'), findsOneWidget);
    expect(find.text('30m'), findsOneWidget);
    expect(find.text('8:00 AM → 7:45 AM'), findsOneWidget);

    // Tap 30m pill and verify preview updates
    await tester.tap(find.text('30m'));
    await tester.pumpAndSettle();
    expect(find.text('8:00 AM → 7:30 AM'), findsOneWidget);

    // Switch back to 15m via custom input
    await tester.enterText(find.widgetWithText(TextField, 'Custom'), '15');
    await tester.pumpAndSettle();
    expect(find.text('8:00 AM → 7:45 AM'), findsOneWidget);

    // Save medication
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Add medication'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add medication'));
    await tester.pumpAndSettle();

    final saved = storage.getAllMedications();
    expect(saved.length, 1);
    final med = saved.first;
    expect(med.name, 'Ibuprofen');
    expect(med.dosage, '500 mg');
    expect(med.frequency, 'specific_days');
    expect(med.specificDays, [3, 4]);
    expect(med.times, ['08:00']);
    expect(med.isReminderEnabled, isTrue);
    expect(med.reminderMode, 'minutesBefore');
    expect(med.reminderMinutesBefore, 15);
    expect(
      med.formatSummary(),
      '500 mg · W, Th · 8:00 AM (15m before)',
    );
  });

  testWidgets('MedTrackScreen displays concise summary with dosage and reminder offset', (tester) async {
    await tester.runAsync(() async {
      await storage.saveMedication(
        Medication(
          id: 'med-1',
          name: 'Vitamin D',
          dosage: '500 mg',
          frequency: 'specific_days',
          specificDays: [3, 4],
          times: ['08:00'],
          isReminderEnabled: true,
          reminderMode: 'minutesBefore',
          reminderMinutesBefore: 15,
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: MedTrackScreen(
          key: const ValueKey('populated'),
          storage: storage,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Vitamin D'), findsOneWidget);
    expect(find.text('500 mg · W, Th · 8:00 AM (15m before)'), findsOneWidget);
  });

  testWidgets('Editing an existing Medication pre-populates dosage and reminder timing', (tester) async {
    final existing = Medication(
      id: 'med-edit',
      name: 'Magnesium',
      dosage: '200 mg',
      frequency: 'everyday',
      times: ['08:00', '20:00'],
      isReminderEnabled: true,
      reminderMode: 'minutesBefore',
      reminderMinutesBefore: 10,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddMedicationModal(storage: storage, medication: existing),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Save changes'), findsNWidgets(2)); // header + button
    expect(find.text('Magnesium'), findsOneWidget);
    expect(find.text('200 mg'), findsOneWidget);
    expect(find.text('10'), findsOneWidget);
    expect(find.text('8:00 AM → 7:50 AM  ·  8:00 PM → 7:50 PM'), findsOneWidget);
  });

  testWidgets('TIMES field uses crisp ink styling and time picker uses circa palette', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CircaColors.theme,
        home: Scaffold(
          body: AddMedicationModal(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final timeText = tester.widget<Text>(find.text('8:00 AM'));
    expect(timeText.style?.color, CircaColors.ink);

    final clockIcon = tester.widget<Icon>(find.byIcon(Icons.access_time));
    expect(clockIcon.color, CircaColors.ink);

    await tester.ensureVisible(find.text('8:00 AM'));
    await tester.tap(find.text('8:00 AM'));
    await tester.pumpAndSettle();

    final pickerTheme = Theme.of(tester.element(find.byType(TimePickerDialog)));
    expect(pickerTheme.timePickerTheme.backgroundColor, CircaColors.warmCream);
    expect(pickerTheme.timePickerTheme.dialBackgroundColor, CircaColors.accentSoft);
    expect(pickerTheme.timePickerTheme.dialHandColor, CircaColors.brandSage);
    expect(pickerTheme.timePickerTheme.entryModeIconColor, CircaColors.brandSage);
    expect(
      WidgetStateProperty.resolveAs(
        pickerTheme.timePickerTheme.dayPeriodColor,
        {WidgetState.selected},
      ),
      CircaColors.brandSage,
    );
    expect(
      WidgetStateProperty.resolveAs(
        pickerTheme.timePickerTheme.dayPeriodColor,
        {},
      ),
      CircaColors.warmCream,
    );
    expect(
      WidgetStateProperty.resolveAs(
        pickerTheme.timePickerTheme.hourMinuteColor,
        {WidgetState.selected},
      ),
      CircaColors.brandSage,
    );
    expect(
      WidgetStateProperty.resolveAs(
        pickerTheme.timePickerTheme.hourMinuteColor,
        {},
      ),
      CircaColors.bg,
    );
    expect(pickerTheme.timePickerTheme.hourMinuteTextStyle?.fontSize, 34);
    expect(pickerTheme.timePickerTheme.dayPeriodTextStyle?.fontSize, 12);
    expect(pickerTheme.timePickerTheme.helpTextStyle?.fontSize, 13);
    expect(
      pickerTheme.timePickerTheme.padding,
      const EdgeInsets.fromLTRB(18, 16, 18, 10),
    );
  });

  testWidgets('Modal sheet height stays locked and scroll hint fades out at bottom', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CircaColors.theme,
        home: Scaffold(
          body: AddMedicationModal(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final modalFinder = find.byType(AddMedicationModal);
    final initialRect = tester.getRect(modalFinder);
    final ctaFinder = find.widgetWithText(ElevatedButton, 'Add medication');
    final initialCtaRect = tester.getRect(ctaFinder);

    // Initially on 800x600 viewport, content overflows so "More options below" is shown
    final hintFadeFinder = find
        .ancestor(
          of: find.text('More options below'),
          matching: find.byType(FadeTransition),
        )
        .first;
    expect(tester.widget<FadeTransition>(hintFadeFinder).opacity.value, 1.0);

    // Adding multiple TIMES rows does not push sheet upward or move pinned CTA
    await tester.ensureVisible(find.text('Add another time'));
    await tester.tap(find.text('Add another time'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add another time'));
    await tester.tap(find.text('Add another time'));
    await tester.pumpAndSettle();

    expect(tester.getRect(modalFinder), initialRect);
    expect(tester.getRect(ctaFinder), initialCtaRect);

    // Scroll to the very bottom of the form body -> hint fades out
    final scrollView = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: modalFinder,
        matching: find.byType(SingleChildScrollView),
      ),
    );
    scrollView.controller!.jumpTo(scrollView.controller!.position.maxScrollExtent);
    await tester.pumpAndSettle();

    expect(tester.widget<FadeTransition>(hintFadeFinder).opacity.value, 0.0);
  });

  testWidgets('MedTrackScreen SCHEDULED header toggles Edit/✓ and deletes via minus button with Undo', (tester) async {
    // Empty state: SCHEDULED is shown and Edit is hidden
    await tester.pumpWidget(
      MaterialApp(
        home: MedTrackScreen(
          key: const ValueKey('empty'),
          storage: storage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SCHEDULED'), findsOneWidget);
    expect(find.text('TRACKING'), findsNothing);
    expect(find.text('Edit'), findsNothing);

    // Seed one medication and one appointment
    await tester.runAsync(() async {
      await storage.saveMedication(
        Medication(
          id: 'med-del-1',
          name: 'Folic Acid',
          dosage: '400 mcg',
          frequency: 'everyday',
          times: ['08:00'],
        ),
      );
      await storage.saveAppointment(
        Appointment(
          id: 'appt-del-1',
          name: 'OB Checkup',
          date: DateTime(2027, 2, 1),
          time: '9:00 AM',
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: MedTrackScreen(
          key: const ValueKey('populated'),
          storage: storage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.byIcon(Icons.remove_rounded), findsNothing);

    // Enter edit mode -> Edit swaps to checkmark, minus buttons appear
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.byIcon(Icons.remove_rounded), findsNWidgets(2));

    // Tapping a card in edit mode does not open the edit modal
    await tester.tap(find.text('Folic Acid'));
    await tester.pumpAndSettle();
    expect(find.text('Save changes'), findsNothing);

    // Tapping the medication minus button removes it and shows Undo
    await tester.tap(find.byIcon(Icons.remove_rounded).first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('Folic Acid'), findsNothing);
    expect(storage.getAllMedications(), isEmpty);
    expect(find.text('Removed Folic Acid'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);

    // Tapping Undo restores the medication
    await tester.tap(find.text('Undo'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    expect(find.text('Folic Acid'), findsOneWidget);
    expect(storage.getAllMedications().length, 1);

    // Tapping checkmark exits edit mode and restores tap-to-edit
    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.byIcon(Icons.remove_rounded), findsNothing);

    await tester.tap(find.text('Folic Acid'));
    await tester.pumpAndSettle();
    expect(find.text('Save changes'), findsNWidgets(2));
  });
}
