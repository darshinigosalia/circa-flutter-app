import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:circa_app/models/appointment.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/medication.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/home/home_tracking_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/utils/route_resolver.dart';

class _InMemoryStorageService extends StorageService {
  UserProfile? _memProfile;

  @override
  UserProfile? get profile => _memProfile;

  @override
  Future<void> saveProfile(UserProfile profile) async {
    _memProfile = profile;
    notifyListeners();
  }

  @override
  DayLog? getLogForDate(DateTime date) => null;

  @override
  List<DayLog> getAllLogs() => [];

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
  testWidgets(
    'Onboarding back/dismiss row appears only on initial arrival after onboarding and disappears after navigating away',
    (tester) async {
      final storage = _InMemoryStorageService();
      await storage.saveProfile(
        UserProfile(
          cycleType: CycleType.noPeriods,
          isPregnant: false,
          showFertility: false,
          hormones: const ['Implant / patch'],
          anchor: {
            'date': DateTime.now().toIso8601String(),
            'interval': 28,
          },
          symptomsToTrack: const ['Nausea'],
          trackMeds: false,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [appRouteObserver],
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => HomeTrackingScreen(storage: storage),
                      ),
                    );
                  },
                  child: const Text('Finish Onboarding'),
                ),
              ),
            ),
          ),
        ),
      );

      // Simulate finishing onboarding and arriving at HomeTrackingScreen.
      await tester.tap(find.text('Finish Onboarding'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeTrackingScreen), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);

      // Navigate to another screen (Charts) and then come back.
      await tester.tap(find.text('Charts'));
      await tester.pumpAndSettle();

      expect(find.byType(HomeTrackingScreen), findsNothing);

      // Pop back to HomeTrackingScreen.
      Navigator.of(tester.element(find.byType(Scaffold).last)).pop();
      await tester.pumpAndSettle();

      expect(find.byType(HomeTrackingScreen), findsOneWidget);
      expect(find.text('Back'), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);
    },
  );
}
