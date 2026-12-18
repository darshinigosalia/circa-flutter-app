import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:circa_app/models/appointment.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/medication.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/models/pregnancy_outcome.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/common/horizontal_date_strip.dart';
import 'package:circa_app/screens/home/home_tracking_screen.dart';
import 'package:circa_app/screens/home/postpartum_home_screen.dart';
import 'package:circa_app/screens/home/recovery_home_screen.dart';
import 'package:circa_app/screens/track/symptoms_sub_screen.dart';
import 'package:circa_app/screens/track/track_hub_screen.dart';
import 'package:circa_app/screens/track/track_month_calendar.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/theme/colors.dart';
import 'package:circa_app/utils/app_clock.dart';

class _InMemoryStorageService extends StorageService {
  final Map<String, DayLog> _memLogs = {};
  UserProfile? _memProfile;

  String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  UserProfile? get profile => _memProfile;

  @override
  Future<void> saveProfile(UserProfile profile) async {
    _memProfile = profile;
    notifyListeners();
  }

  @override
  DayLog? getLogForDate(DateTime date) => _memLogs[_key(date)];

  @override
  List<DayLog> getAllLogs() => _memLogs.values.toList();

  @override
  List<Medication> getAllMedications() => [];

  @override
  List<Appointment> getAllAppointments() => [];

  @override
  Future<void> saveLog(DayLog log) async {
    _memLogs[_key(log.date)] = log;
    notifyListeners();
  }

  @override
  dynamic getSetting(String key, {dynamic defaultValue}) => defaultValue;

  @override
  double computeLogoAngle([DateTime? date]) => 0.0;

  @override
  Future<void> clearAllData() async {
    _memLogs.clear();
    _memProfile = null;
    notifyListeners();
  }
}

void main() {
  late _InMemoryStorageService storage;

  setUp(() async {
    AppClock.reset();
    storage = _InMemoryStorageService();
    await storage.saveProfile(UserProfile(
      cycleType: CycleType.noPeriods,
      isPregnant: false,
      showFertility: false,
    ));
  });

  tearDown(() {
    AppClock.reset();
  });

  testWidgets(
      'Non-bleeding non-pregnant Track screen shows calendar, Symptoms, Notes, Save log, and two-state check icon',
      (WidgetTester tester) async {
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: fixedNow,
        storage: storage,
        data: OnboardingData(cycleType: CycleType.noPeriods),
      ),
    ));
    await tester.pumpAndSettle();

    // Simplified layout widgets present
    expect(find.byType(TrackMonthCalendar), findsOneWidget);
    expect(find.text('Track'), findsOneWidget);
    expect(find.text('Symptoms'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Save log'), findsOneWidget);

    // Excluded widgets from cycle/pregnancy flow
    expect(find.byType(HorizontalDateStrip), findsNothing);
    expect(find.text('Basal Body Temp'), findsNothing);
    expect(find.text('Log intercourse'), findsNothing);
    expect(find.text('Started contraception / IUD'), findsNothing);
    expect(find.text('Period started'), findsNothing);
    expect(find.text("Save today's log"), findsNothing);
    expect(find.byIcon(Icons.calendar_today_outlined), findsNothing);

    // Top-right check icon is initially muted and disabled
    final checkBtnInitial = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.check),
    );
    expect(checkBtnInitial.onPressed, isNull);
    expect((checkBtnInitial.icon as Icon).color, equals(CircaColors.muted));

    // Type into inline Notes field -> check icon becomes active & brandSage (#3B5247)
    await tester.enterText(find.byType(TextField), 'Took pill this morning');
    await tester.pump();

    final checkBtnDirty = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.check),
    );
    expect(checkBtnDirty.onPressed, isNotNull);
    expect((checkBtnDirty.icon as Icon).color, equals(CircaColors.brandSage));

    // Tap top-right check icon to save and jump back to home screen
    await tester.tap(find.widgetWithIcon(IconButton, Icons.check));
    await tester.pumpAndSettle();

    expect(find.text('Saved ✓'), findsNothing);
    expect(find.byType(HomeTrackingScreen), findsOneWidget);
    expect(find.text('LOGGED TODAY'), findsOneWidget);
    expect(find.text('Took pill this morning'), findsOneWidget);
    final saved = storage.getLogForDate(DateTime(2026, 8, 12));
    expect(saved, isNotNull);
    expect(saved!.notes, equals('Took pill this morning'));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'HomeTrackingScreen displays symptoms and notes logged for today',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await storage.saveLog(DayLog(
      date: DateTime(2026, 8, 12),
      loggedAt: fixedNow,
      symptoms: {'Fatigue': 'Mild', 'Mood changes': 'Positive'},
      notes: 'Slept well last night',
    ));

    await tester.pumpWidget(MaterialApp(
      home: HomeTrackingScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    expect(find.text('LOGGED TODAY'), findsOneWidget);
    expect(find.text('2 SYMPTOMS LOGGED'), findsOneWidget);
    expect(find.text('Fatigue: Mild'), findsOneWidget);
    expect(find.text('Positive mood'), findsOneWidget);
    expect(find.text('Slept well last night'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'HomeTrackingScreen centers date header and navigates days with prev/next arrows',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await storage.saveLog(DayLog(
      date: DateTime(2026, 8, 11),
      loggedAt: fixedNow,
      notes: 'Yesterday note',
    ));

    await tester.pumpWidget(MaterialApp(
      home: HomeTrackingScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    final dateTextFinder = find.text('WEDNESDAY, AUGUST 12');
    expect(dateTextFinder, findsOneWidget);
    expect(tester.widget<Text>(dateTextFinder).textAlign, equals(TextAlign.center));

    // Previous day
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('TUESDAY, AUGUST 11'), findsOneWidget);
    expect(find.text('LOGGED ON AUG 11'), findsOneWidget);
    expect(find.text('Yesterday note'), findsOneWidget);

    // Next day (back to today) and one more day forward
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('WEDNESDAY, AUGUST 12'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('THURSDAY, AUGUST 13'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'Calendar date tap switches context, loads saved data, and Save log persists for selected date',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await storage.saveLog(DayLog(
      date: DateTime(2026, 8, 5),
      loggedAt: DateTime(2026, 8, 5, 9),
      symptoms: {'Fatigue': 'Mild'},
      notes: 'Existing note on Aug 5',
    ));

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: fixedNow,
        storage: storage,
        data: OnboardingData(cycleType: CycleType.noPeriods),
      ),
    ));
    await tester.pumpAndSettle();

    // Tap day 5 on calendar
    await tester.tap(find.text('5'));
    await tester.pumpAndSettle();

    expect(find.text('Logging for Wed, Aug 5'), findsOneWidget);
    expect(find.text('1 logged'), findsOneWidget);
    final notesField = tester.widget<TextField>(find.byType(TextField));
    expect(notesField.controller?.text, equals('Existing note on Aug 5'));

    // Tap day 10 on calendar (empty day), enter note, and save via bottom "Save log"
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();

    expect(find.text('Logging for Mon, Aug 10'), findsOneWidget);
    expect(find.text("Log how you're feeling"), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Note for Aug 10');
    await tester.pump();

    await tester.tap(find.text('Save log'));
    await tester.pumpAndSettle();

    expect(find.text('Saved ✓'), findsNothing);
    expect(find.byType(HomeTrackingScreen), findsOneWidget);
    final savedAug10 = storage.getLogForDate(DateTime(2026, 8, 10));
    expect(savedAug10, isNotNull);
    expect(savedAug10!.notes, equals('Note for Aug 10'));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Calendar supports month navigation and collapsing/expanding',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: fixedNow,
        storage: storage,
        data: OnboardingData(cycleType: CycleType.noPeriods),
      ),
    ));
    await tester.pumpAndSettle();

    // Navigate to previous month and verify month header updates
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('July 2026'), findsOneWidget);

    // Collapse calendar and verify it still renders cleanly
    await tester.tap(find.text('July 2026'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.keyboard_arrow_down), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Tapping pen icon on HomeTrackingScreen opens TrackHubScreen directly',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await tester.pumpWidget(MaterialApp(
      home: HomeTrackingScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();

    expect(find.byType(TrackHubScreen), findsOneWidget);
    expect(find.byType(SymptomsSubScreen), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Tapping Symptoms opens SymptomsSubScreen for selected calendar date',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: fixedNow,
        storage: storage,
        data: OnboardingData(cycleType: CycleType.noPeriods),
      ),
    ));
    await tester.pumpAndSettle();

    // Select Aug 7
    await tester.tap(find.text('7'));
    await tester.pumpAndSettle();

    // Open SymptomsSubScreen
    await tester.tap(find.text('Symptoms'));
    await tester.pumpAndSettle();

    expect(find.byType(SymptomsSubScreen), findsOneWidget);
    final subScreen = tester.widget<SymptomsSubScreen>(find.byType(SymptomsSubScreen));
    expect(subScreen.draft.date, equals(DateTime(2026, 8, 7)));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Pregnant and period-tracking users keep the existing Track screen',
      (WidgetTester tester) async {
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await storage.saveProfile(UserProfile(
      cycleType: CycleType.noPeriods,
      isPregnant: true,
      showFertility: false,
    ));

    await tester.pumpWidget(MaterialApp(
      home: TrackHubScreen(
        date: fixedNow,
        storage: storage,
        data: OnboardingData(cycleType: CycleType.noPeriods, isPregnant: true),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(HorizontalDateStrip), findsOneWidget);
    expect(find.byType(TrackMonthCalendar), findsNothing);
    expect(find.text('Basal Body Temp'), findsOneWidget);
    expect(find.text('Log intercourse'), findsOneWidget);
    expect(find.text('Started contraception / IUD'), findsOneWidget);
    expect(find.text("Save today's log"), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('HomeTrackingScreen shows no symptom chips in Quick Log when symptomsToTrack is empty',
      (WidgetTester tester) async {
    final fixedNow = DateTime(2026, 8, 12, 10, 0);
    AppClock.setFixedTime(fixedNow);

    await storage.saveProfile(UserProfile(
      cycleType: CycleType.noPeriods,
      isPregnant: false,
      showFertility: false,
      symptomsToTrack: const [],
    ));

    await tester.pumpWidget(MaterialApp(
      home: HomeTrackingScreen(storage: storage),
    ));
    await tester.pumpAndSettle();

    expect(find.text('QUICK LOG'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    expect(find.text('+ More'), findsNothing);
    expect(find.text('Cramps'), findsNothing);
    expect(find.text('Mood changes'), findsNothing);
    expect(find.text('Fatigue'), findsNothing);
    expect(find.text('Headaches'), findsNothing);
    expect(find.text('Bloating'), findsNothing);
    expect(find.text('Breast tenderness'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('PostpartumHomeScreen shows no default symptom chips when symptomsToTrack is empty',
      (WidgetTester tester) async {
    AppClock.setFixedTime(DateTime(2026, 9, 15, 10, 0));

    await storage.saveProfile(UserProfile(
      cycleType: CycleType.noPeriods,
      showFertility: false,
      pregnancyOutcome: PregnancyOutcome.postpartum,
      recoveryStartedAt: DateTime(2026, 9, 10),
      symptomsToTrack: const [],
    ));

    await tester.pumpWidget(MaterialApp(home: PostpartumHomeScreen(storage: storage)));
    await tester.pumpAndSettle();

    expect(find.text("TODAY'S GENTLE CHECK-IN"), findsOneWidget);
    expect(find.text('+ More'), findsOneWidget);
    expect(find.text('Lochia (bleeding)'), findsNothing);
    expect(find.text('Mood'), findsNothing);
    expect(find.text('Sleep'), findsNothing);
    expect(find.text('Pain'), findsNothing);
    expect(find.text('Energy'), findsNothing);
    expect(find.text('Feeding'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('RecoveryHomeScreen shows no default symptom chips when symptomsToTrack is empty',
      (WidgetTester tester) async {
    AppClock.setFixedTime(DateTime(2026, 9, 15, 10, 0));

    await storage.saveProfile(UserProfile(
      cycleType: CycleType.noPeriods,
      showFertility: false,
      pregnancyOutcome: PregnancyOutcome.recovery,
      recoveryStartedAt: DateTime(2026, 9, 10),
      symptomsToTrack: const [],
    ));

    await tester.pumpWidget(MaterialApp(home: RecoveryHomeScreen(storage: storage)));
    await tester.pumpAndSettle();

    expect(find.text("IF YOU'D LIKE TO LOG SOMETHING"), findsOneWidget);
    expect(find.text('+ More'), findsOneWidget);
    expect(find.text('Mood'), findsNothing);
    expect(find.text('Bleeding'), findsNothing);
    expect(find.text('Cramps'), findsNothing);
    expect(find.text('Sleep'), findsNothing);
    expect(find.text('Energy'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
}
