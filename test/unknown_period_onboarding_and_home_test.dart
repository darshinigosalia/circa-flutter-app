import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:circa_app/models/appointment.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/medication.dart';
import 'package:circa_app/models/onboarding_data.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/common/horizontal_date_strip.dart';
import 'package:circa_app/screens/home/cycle_home_screen.dart';
import 'package:circa_app/screens/home/unknown_period_home_screen.dart';
import 'package:circa_app/screens/onboarding/date_entry_screen.dart';
import 'package:circa_app/screens/track/track_hub_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/theme/colors.dart';
import 'package:circa_app/utils/cycle_math.dart';
import 'package:circa_app/utils/route_resolver.dart';

class _InMemoryStorageService extends StorageService {
  UserProfile? _memProfile;
  final Map<String, DayLog> _memLogs = {};

  @override
  bool get isInitialized => true;

  @override
  UserProfile? get profile => _memProfile;

  @override
  DateTime? get mostRecentPeriodStart => _memProfile?.lastPeriod;

  @override
  Future<void> saveProfile(UserProfile profile) async {
    _memProfile = profile;
    notifyListeners();
  }

  @override
  Future<void> seedFromOnboarding(UserProfile profile) async {
    _memProfile = profile;
    notifyListeners();
  }

  @override
  DayLog? getLogForDate(DateTime date) {
    return _memLogs[StorageService.dateKey(date)];
  }

  @override
  List<DayLog> getAllLogs() {
    return _memLogs.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Future<void> saveLog(DayLog log) async {
    final normalized = CycleMath.normalizeDate(log.date);
    _memLogs[StorageService.dateKey(normalized)] = log;
    if (_memProfile != null &&
        _memProfile!.cycleType == CycleType.periods &&
        !_memProfile!.isPregnant &&
        _memProfile!.pregnancyOutcome == null) {
      if (CycleMath.isPeriodBleedingLog(log)) {
        _memProfile = _memProfile!.copyWith(
          lastPeriod: normalized,
          hasUnknownLastPeriod: false,
        );
      }
    }
    notifyListeners();
  }

  @override
  List<Medication> getAllMedications() => [];

  @override
  List<Appointment> getAllAppointments() => [];

  @override
  dynamic getSetting(String key, {dynamic defaultValue}) => defaultValue;

  @override
  double computeLogoAngle([DateTime? date]) => 0.0;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('UserProfile & route_resolver for unknown last period', () {
    test('UserProfile serializes and deserializes hasUnknownLastPeriod', () {
      final defaultProfile = UserProfile(
        cycleType: CycleType.periods,
        showFertility: false,
      );
      expect(defaultProfile.hasUnknownLastPeriod, isFalse);
      expect(UserProfile.fromJson(defaultProfile.toJson()).hasUnknownLastPeriod, isFalse);

      final unknownProfile = defaultProfile.copyWith(hasUnknownLastPeriod: true);
      expect(unknownProfile.hasUnknownLastPeriod, isTrue);
      expect(UserProfile.fromJson(unknownProfile.toJson()).hasUnknownLastPeriod, isTrue);
    });

    test('resolveHome returns UnknownPeriodHomeScreen when hasUnknownLastPeriod is true', () {
      final storage = _InMemoryStorageService();
      final profile = UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: null,
        showFertility: false,
        hasUnknownLastPeriod: true,
      );
      expect(resolveHome(profile, storage), isA<UnknownPeriodHomeScreen>());
    });

    test('resolveHome returns DateEntryScreen when lastPeriod is null and hasUnknownLastPeriod is false', () {
      final storage = _InMemoryStorageService();
      final profile = UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: null,
        showFertility: false,
        hasUnknownLastPeriod: false,
      );
      expect(resolveHome(profile, storage), isA<DateEntryScreen>());
    });
  });

  group('ForgotPeriodScreen onboarding loop fix', () {
    testWidgets('Got it completes onboarding, persists flag, and lands on UnknownPeriodHomeScreen', (tester) async {
      final storage = _InMemoryStorageService();
      final data = OnboardingData(
        cycleType: CycleType.periods,
        isPregnant: false,
        showFertility: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DateEntryScreen(data: data, storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text("Can't remember your last period? →"));
      await tester.pumpAndSettle();

      expect(find.text("No worries at all."), findsOneWidget);
      // AppBar back button should not exist; "I remember now" is the only back button.
      expect(find.byIcon(Icons.arrow_back), findsNothing);

      await tester.tap(find.text("Got it"));
      await tester.pumpAndSettle();

      expect(storage.profile?.hasUnknownLastPeriod, isTrue);
      expect(storage.profile?.lastPeriod, isNull);
      expect(find.byType(UnknownPeriodHomeScreen), findsOneWidget);
      expect(find.byType(DateEntryScreen), findsNothing);
    });

    testWidgets('Track a symptom today opens TrackHubScreen and back returns to UnknownPeriodHomeScreen', (tester) async {
      final storage = _InMemoryStorageService();
      final data = OnboardingData(
        cycleType: CycleType.periods,
        isPregnant: false,
        showFertility: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DateEntryScreen(data: data, storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text("Can't remember your last period? →"));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Track a symptom today"));
      await tester.pumpAndSettle();

      expect(storage.profile?.hasUnknownLastPeriod, isTrue);
      expect(find.byType(TrackHubScreen), findsOneWidget);

      // Simulate pressing Back from TrackHubScreen
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.byType(UnknownPeriodHomeScreen), findsOneWidget);
      expect(find.byType(DateEntryScreen), findsNothing);
    });

    testWidgets('Track a symptom today opens TrackHubScreen and saving returns to UnknownPeriodHomeScreen', (tester) async {
      final storage = _InMemoryStorageService();
      final data = OnboardingData(
        cycleType: CycleType.periods,
        isPregnant: false,
        showFertility: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DateEntryScreen(data: data, storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text("Can't remember your last period? →"));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Track a symptom today"));
      await tester.pumpAndSettle();

      expect(find.byType(TrackHubScreen), findsOneWidget);

      await tester.tap(find.text("Save today's log"));
      await tester.pumpAndSettle();

      expect(find.byType(UnknownPeriodHomeScreen), findsOneWidget);
      expect(find.byType(DateEntryScreen), findsNothing);
    });

    testWidgets('I remember now routes back to DateEntryScreen', (tester) async {
      final storage = _InMemoryStorageService();
      final data = OnboardingData(
        cycleType: CycleType.periods,
        isPregnant: false,
        showFertility: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DateEntryScreen(data: data, storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text("Can't remember your last period? →"));
      await tester.pumpAndSettle();

      await tester.tap(find.text("I remember now"));
      await tester.pumpAndSettle();

      expect(find.byType(DateEntryScreen), findsOneWidget);
      expect(find.text("When was your last period?"), findsOneWidget);
    });
  });

  group('UnknownPeriodHomeScreen', () {
    testWidgets('renders cream background, calendar strip, Period started card, and sections without anchor/predictions', (tester) async {
      final storage = _InMemoryStorageService();
      await storage.saveProfile(
        UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: null,
          showFertility: true,
          hasUnknownLastPeriod: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: UnknownPeriodHomeScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, CircaColors.warmCream);

      expect(find.text("circa"), findsOneWidget);
      expect(find.byType(HorizontalDateStrip), findsOneWidget);
      expect(find.text("How are you feeling today?"), findsOneWidget);
      expect(find.text("Period started"), findsOneWidget);
      expect(find.byIcon(Icons.water_drop_outlined), findsNothing);
      expect(find.text("YOUR ANCHOR"), findsNothing);
      expect(find.text("QUICK LOG"), findsOneWidget);
      expect(find.text("TODAY"), findsOneWidget);
      expect(find.text("UPCOMING"), findsOneWidget);
      expect(find.text("Track"), findsOneWidget);
      expect(find.text("Charts"), findsOneWidget);
      expect(find.text("Cramps"), findsNothing);
      expect(find.text("Fatigue"), findsNothing);
      expect(find.text("Headaches"), findsNothing);
      expect(find.text("Bloating"), findsNothing);
      expect(find.text("Mood changes"), findsNothing);
      expect(find.text("Breast tenderness"), findsNothing);
    });

    testWidgets('tapping Period started and confirming clears flag and transitions to CycleHomeScreen', (tester) async {
      final storage = _InMemoryStorageService();
      await storage.saveProfile(
        UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: null,
          showFertility: false,
          hasUnknownLastPeriod: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: UnknownPeriodHomeScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text("Period started"));
      await tester.pumpAndSettle();

      expect(find.text("Set Day 1 of your cycle"), findsOneWidget);
      await tester.tap(find.text("Confirm"));
      await tester.pumpAndSettle();

      expect(storage.profile?.hasUnknownLastPeriod, isFalse);
      expect(storage.profile?.lastPeriod, isNotNull);
      expect(find.byType(CycleHomeScreen), findsOneWidget);
    });
  });
}
