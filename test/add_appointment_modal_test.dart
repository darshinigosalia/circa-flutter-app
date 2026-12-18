import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/appointment.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/track/add_appointment_modal.dart';
import 'package:circa_app/screens/track/med_track_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/theme/colors.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    tempDir = Directory.systemTemp.createTempSync('circa_appt_modal_test_');
    Hive.init(tempDir.path);
  });

  setUp(() async {
    storage = StorageService(
      boxSuffix: '_appt_test_${DateTime.now().microsecondsSinceEpoch}',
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

  test('Appointment recurrence advances automatically and respects end conditions', () {
    final biweekly = Appointment(
      id: 'a1',
      name: 'OB Checkup',
      date: DateTime(2027, 1, 9),
      time: '9:00 AM',
      isReminderEnabled: true,
      repeatRule: 'biweekly',
      endType: 'afterCount',
      endCount: 3,
    );

    // Before first visit: Jan 9, Jan 23, Feb 6
    expect(
      biweekly.upcomingOccurrences(fromDate: DateTime(2027, 1, 1), limit: 5),
      [DateTime(2027, 1, 9), DateTime(2027, 1, 23), DateTime(2027, 2, 6)],
    );

    // After Jan 9 passes: advances automatically to Jan 23
    expect(
      biweekly.formatSummary(referenceDate: DateTime(2027, 1, 10)),
      'Every 2 weeks · Next: Jan 23 · 9:00 AM',
    );

    // After all 3 visits pass: Ended
    expect(
      biweekly.formatSummary(referenceDate: DateTime(2027, 2, 10)),
      'Every 2 weeks · Ended',
    );

    // Monthly clamps Jan 31 -> Feb 28
    final monthly = Appointment(
      id: 'a2',
      name: 'Monthly Lab',
      date: DateTime(2027, 1, 31),
      repeatRule: 'monthly',
      endType: 'onDate',
      endDate: DateTime(2027, 3, 31),
    );
    expect(
      monthly.upcomingOccurrences(fromDate: DateTime(2027, 1, 1), limit: 5),
      [DateTime(2027, 1, 31), DateTime(2027, 2, 28), DateTime(2027, 3, 31)],
    );
  });

  testWidgets('REPEAT section defaults to One-time and reveals ENDS for recurring options', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddAppointmentModal(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('REPEAT'), findsOneWidget);
    expect(find.text('One-time'), findsOneWidget);
    expect(find.text('Weekly'), findsOneWidget);
    expect(find.text('Every 2 Weeks'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);

    // ENDS is hidden when One-time is selected
    expect(find.text('ENDS'), findsNothing);

    // Select Every 2 Weeks -> reveals ENDS
    await tester.ensureVisible(find.text('Every 2 Weeks'));
    await tester.tap(find.text('Every 2 Weeks'));
    await tester.pumpAndSettle();

    expect(find.text('ENDS'), findsOneWidget);
    expect(find.text('Never'), findsOneWidget);
    expect(find.text('After X visits'), findsOneWidget);
    expect(find.text('On date'), findsOneWidget);
    // Not in pregnancy mode -> Until due date is absent
    expect(find.text('Until due date'), findsNothing);

    // Select After X visits
    await tester.ensureVisible(find.text('After X visits'));
    await tester.tap(find.text('After X visits'));
    await tester.pumpAndSettle();
    expect(find.text('4 visits'), findsOneWidget);
    expect(find.text('6 visits'), findsOneWidget);
    expect(find.text('8 visits'), findsOneWidget);

    // Switching back to One-time hides ENDS
    await tester.ensureVisible(find.text('One-time'));
    await tester.tap(find.text('One-time'));
    await tester.pumpAndSettle();
    expect(find.text('ENDS'), findsNothing);
  });

  testWidgets('Pregnancy mode shows Until due date end option and saves recurring appointment', (tester) async {
    await tester.runAsync(() async {
      await storage.saveProfile(
        UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: DateTime(2026, 6, 1),
          showFertility: false,
          isPregnant: true,
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddAppointmentModal(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Appointment name'),
      'OB Checkup',
    );

    // Pick date
    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Select Every 2 Weeks and Until due date
    await tester.ensureVisible(find.text('Every 2 Weeks'));
    await tester.tap(find.text('Every 2 Weeks'));
    await tester.pumpAndSettle();

    expect(find.text('Until due date'), findsOneWidget);
    await tester.ensureVisible(find.text('Until due date'));
    await tester.tap(find.text('Until due date'));
    await tester.pumpAndSettle();

    // Enable reminder
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    // Save
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Add appointment'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add appointment'));
    await tester.pumpAndSettle();

    final saved = storage.getAllAppointments();
    expect(saved.length, 1);
    final appt = saved.first;
    expect(appt.name, 'OB Checkup');
    expect(appt.repeatRule, 'biweekly');
    expect(appt.endType, 'untilDueDate');
    expect(appt.endDate, isNotNull);
    expect(appt.isReminderEnabled, isTrue);
  });

  testWidgets('MedTrackScreen displays recurring appointment summary', (tester) async {
    await tester.runAsync(() async {
      await storage.saveAppointment(
        Appointment(
          id: 'appt-1',
          name: 'Prenatal Visit',
          date: DateTime(2027, 1, 23),
          time: '9:00 AM',
          isReminderEnabled: true,
          repeatRule: 'biweekly',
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

    expect(find.text('Prenatal Visit'), findsOneWidget);
    expect(find.text('Every 2 weeks · Next: Jan 23 · 9:00 AM'), findsOneWidget);
  });

  testWidgets('Time (opt) uses shared circa time picker and renders selected time in primary ink', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: CircaColors.theme,
        home: Scaffold(
          body: AddAppointmentModal(storage: storage),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Empty placeholder uses muted styling
    final placeholder = tester.widget<Text>(find.text('Time (opt)'));
    expect(placeholder.style?.color, CircaColors.muted);

    // Tapping Time (opt) opens the shared circa time picker
    await tester.ensureVisible(find.text('Time (opt)'));
    await tester.tap(find.text('Time (opt)'));
    await tester.pumpAndSettle();

    final pickerTheme = Theme.of(tester.element(find.byType(TimePickerDialog)));
    expect(pickerTheme.timePickerTheme.backgroundColor, CircaColors.warmCream);
    expect(pickerTheme.timePickerTheme.dialBackgroundColor, CircaColors.accentSoft);
    expect(pickerTheme.timePickerTheme.dialHandColor, CircaColors.brandSage);
    expect(pickerTheme.timePickerTheme.hourMinuteTextStyle?.fontSize, 34);
    expect(pickerTheme.timePickerTheme.dayPeriodTextStyle?.fontSize, 12);
    expect(pickerTheme.timePickerTheme.helpTextStyle?.fontSize, 13);

    // Confirming OK renders selected time (9:00 AM) with crisp primary dark ink
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final selectedTimeText = tester.widget<Text>(find.text('9:00 AM'));
    expect(selectedTimeText.style?.color, CircaColors.ink);
  });
}
