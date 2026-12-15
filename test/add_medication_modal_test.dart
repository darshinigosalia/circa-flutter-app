import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/medication.dart';
import 'package:circa_app/screens/track/add_medication_modal.dart';
import 'package:circa_app/screens/track/med_track_screen.dart';
import 'package:circa_app/services/storage_service.dart';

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
        home: MedTrackScreen(storage: storage),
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
}
