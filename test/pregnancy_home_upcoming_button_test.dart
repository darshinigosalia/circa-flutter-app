import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/home/pregnancy_home_screen.dart';
import 'package:circa_app/screens/track/med_track_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/utils/app_clock.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    AppClock.setFixedTime(DateTime(2026, 8, 15));
    tempDir = Directory.systemTemp.createTempSync('pregnancy_home_test_');
    Hive.init(tempDir.path);
    storage = StorageService(
      boxSuffix: '_ph_test_${DateTime.now().microsecondsSinceEpoch}',
    );
    await storage.init();
    await storage.saveProfile(
      UserProfile(
        cycleType: CycleType.periods,
        cycleLengthInDays: 28,
        periodLengthInDays: 4,
        lastPeriod: DateTime(2026, 6, 1),
        isPregnant: true,
        showFertility: false,
      ),
    );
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

  Finder findRingBackdrop() {
    return find.byWidgetPredicate((widget) {
      if (widget is Container && widget.decoration is BoxDecoration) {
        final decoration = widget.decoration as BoxDecoration;
        final border = decoration.border;
        return decoration.shape == BoxShape.circle &&
            decoration.color == null &&
            border is Border &&
            border.top.color == const Color(0xFFC8C6C0) &&
            border.top.width == 1.5;
      }
      return false;
    });
  }

  testWidgets(
    'UPCOMING + button plays hollow grey ring pop-in, navigates to MedTrackScreen, and resets on return',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(home: PregnancyHomeScreen(storage: storage)),
      );
      await tester.pumpAndSettle();

      final addIconFinder = find.byIcon(Icons.add);
      expect(addIconFinder, findsOneWidget);

      // Verify generous 44x44 touch target with HitTestBehavior.opaque
      final gestureFinder = find.ancestor(
        of: addIconFinder,
        matching: find.byWidgetPredicate(
          (w) => w is GestureDetector && w.behavior == HitTestBehavior.opaque,
        ),
      );
      expect(gestureFinder, findsOneWidget);
      final tapTargetSize = tester.getSize(gestureFinder);
      expect(tapTargetSize.width, greaterThanOrEqualTo(44));
      expect(tapTargetSize.height, greaterThanOrEqualTo(44));

      // Verify ring backdrop initial state (opacity 0.0, scale 0.65)
      final ringFinder = findRingBackdrop();
      expect(ringFinder, findsOneWidget);
      final ringSize = tester.getSize(ringFinder);
      expect(ringSize.width, inInclusiveRange(36, 40));
      expect(ringSize.height, inInclusiveRange(36, 40));

      FadeTransition fadeWidget() => tester.widget<FadeTransition>(
            find.ancestor(of: ringFinder, matching: find.byType(FadeTransition)).first,
          );
      ScaleTransition scaleWidget() => tester.widget<ScaleTransition>(
            find.ancestor(of: ringFinder, matching: find.byType(ScaleTransition)).first,
          );

      expect(fadeWidget().opacity.value, 0.0);
      expect(scaleWidget().scale.value, closeTo(0.65, 0.001));

      // Tap the + button
      await tester.tap(gestureFinder);
      await tester.pump();

      // Mid-animation (~80ms): ring is animating in and MedTrackScreen has not opened yet
      await tester.pump(const Duration(milliseconds: 80));
      expect(fadeWidget().opacity.value, greaterThan(0.0));
      expect(fadeWidget().opacity.value, lessThan(1.0));
      expect(scaleWidget().scale.value, greaterThan(0.65));
      expect(scaleWidget().scale.value, lessThan(1.0));
      expect(find.byType(MedTrackScreen), findsNothing);

      // Finish pop-in animation (remaining 80ms -> 160ms total)
      await tester.pump(const Duration(milliseconds: 80));
      expect(fadeWidget().opacity.value, closeTo(1.0, 0.001));
      expect(scaleWidget().scale.value, closeTo(1.0, 0.001));

      // Settle route transition into MedTrackScreen
      await tester.pumpAndSettle();
      expect(find.byType(MedTrackScreen), findsOneWidget);

      // Navigate back to PregnancyHomeScreen
      final NavigatorState navigator = tester.state(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();

      expect(find.byType(MedTrackScreen), findsNothing);
      expect(find.byType(PregnancyHomeScreen), findsOneWidget);

      // Ring state should be cleanly reset so tapping + again replays the pop-in
      expect(fadeWidget().opacity.value, 0.0);
      expect(scaleWidget().scale.value, closeTo(0.65, 0.001));

      // Tap + a second time and verify it animates again
      await tester.tap(gestureFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(fadeWidget().opacity.value, greaterThan(0.0));
      expect(scaleWidget().scale.value, greaterThan(0.65));

      await tester.pumpAndSettle();
      expect(find.byType(MedTrackScreen), findsOneWidget);
    },
  );
}
