import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/charts/chart_tracker_models.dart';
import 'package:circa_app/screens/charts/charts_screen.dart';
import 'package:circa_app/screens/charts/tracker_sparkline_card.dart';
import 'package:circa_app/screens/home/home_tracking_screen.dart';
import 'package:circa_app/screens/track/symptoms_sub_screen.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/utils/app_clock.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;
  final fixedNow = DateTime(2026, 12, 15, 10, 0);

  final earthyPalette = <Color>{
    const Color(0xFF3B5247), // forest sage
    const Color(0xFF5C4B3B), // warm umber
    const Color(0xFF4A5D6A), // muted slate
  };

  setUp(() async {
    AppClock.setFixedTime(fixedNow);
    tempDir = Directory.systemTemp.createTempSync('circa_np_charts_sym_test_');
    Hive.init(tempDir.path);
    storage = StorageService(
      boxSuffix: '_np_cs_test_${DateTime.now().microsecondsSinceEpoch}',
    );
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

  group('Non-bleeding, non-pregnant Charts', () {
    test(
        'Registry removes bleeding_flow and creates distinct earthy hormone/contraception trackers',
        () {
      final profile = UserProfile(
        cycleType: CycleType.noPeriods,
        isPregnant: false,
        showFertility: false,
        hormones: [
          'Birth control pill',
          'IUD',
          'Testosterone',
        ],
        anchor: {
          'type': 'Gender-affirming hormone therapy (GAHT)',
          'date': '2026-12-01T00:00:00.000',
          'interval': 7,
        },
      );

      final trackers = ChartTrackerRegistry.trackersForMode(
        ChartMode.cycle,
        profile: profile,
      );

      expect(trackers.any((t) => t.id == 'bleeding_flow'), isFalse);
      expect(trackers.any((t) => t.id == 'feeding'), isFalse);

      final hormoneTrackers =
          trackers.where((t) => ChartTrackerRegistry.isHormoneTrackerId(t.id)).toList();
      expect(hormoneTrackers.length, 4);
      expect(
        hormoneTrackers.map((t) => t.label).toList(),
        [
          'Birth control pill',
          'IUD',
          'Testosterone',
          'Gender-affirming hormone therapy (GAHT)',
        ],
      );

      // Distinct shapes and strictly earthy palette colors (no red/pink)
      final shapes = hormoneTrackers.map((t) => t.shape).toSet();
      expect(shapes.length, 4);
      for (final t in hormoneTrackers) {
        expect(earthyPalette.contains(t.color), isTrue);
      }
    });

    testWidgets(
        'ChartsScreen hides Bleeding flow and renders each selected hormone/contraception row with sparkline',
        (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.noPeriods,
          isPregnant: false,
          showFertility: false,
          hormones: ['Birth control pill', 'Testosterone'],
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 10),
          loggedAt: fixedNow,
          symptoms: {'Testosterone': 'Weekly dose'},
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 12),
          loggedAt: fixedNow,
          contraceptionType: 'Birth control pill',
        ));
      });

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(home: ChartsScreen(storage: storage)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bleeding flow'), findsNothing);
      expect(find.text('Birth control pill'), findsWidgets);
      expect(find.text('Testosterone'), findsWidgets);

      // Tap Testosterone row label to open its sparkline card
      await tester.tap(find.text('Testosterone').last);
      await tester.pumpAndSettle();

      expect(find.byType(TrackerSparklineCard), findsOneWidget);
      final cycleCard = tester.widget<TrackerSparklineCard>(
        find.byType(TrackerSparklineCard),
      );
      expect(cycleCard.series.kind, SparklineSeriesKind.binary);
      expect(cycleCard.series.loggedCount, 1);

      // Switch to Month view and reopen sparkline to verify it adapts to Month
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Testosterone').last);
      await tester.pumpAndSettle();
      expect(find.byType(TrackerSparklineCard), findsOneWidget);
      expect(find.text('Dec 2026'), findsWidgets);

      await tester.binding.setSurfaceSize(null);
    });
  });

  group('Non-bleeding, non-pregnant Symptoms & Quick Log', () {
    testWidgets(
        'SymptomsSubScreen hides Bleeding flow and Feeding for non-bleeding, non-pregnant users',
        (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.noPeriods,
          isPregnant: false,
          showFertility: false,
        ));
      });

      final draft = DayLog(date: fixedNow, loggedAt: fixedNow);
      await tester.pumpWidget(
        MaterialApp(
          home: SymptomsSubScreen(draft: draft, storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bleeding flow'), findsNothing);
      expect(find.text('Feeding'), findsNothing);
      expect(find.text('Discharge'), findsOneWidget);
      expect(find.text('Cramps'), findsOneWidget);
    });

    testWidgets(
        'SymptomsSubScreen preserves Bleeding flow and Feeding for menstrual cycle and pregnancy users',
        (tester) async {
      // Menstrual cycle user
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.periods,
          isPregnant: false,
          showFertility: false,
        ));
      });

      final draft = DayLog(date: fixedNow, loggedAt: fixedNow);
      await tester.pumpWidget(
        MaterialApp(
          home: SymptomsSubScreen(draft: draft, storage: storage),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bleeding flow'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Feeding'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Feeding'), findsOneWidget);

      // Pregnant user
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.noPeriods,
          isPregnant: true,
          showFertility: false,
        ));
      });

      await tester.pumpWidget(
        MaterialApp(
          home: SymptomsSubScreen(draft: draft, storage: storage),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bleeding flow'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Feeding'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Feeding'), findsOneWidget);
    });

    testWidgets(
        'HomeTrackingScreen Quick Log hides Bleeding flow and Feeding chips for non-bleeding, non-pregnant users',
        (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.noPeriods,
          isPregnant: false,
          showFertility: false,
          symptomsToTrack: [
            'Bleeding flow',
            'Bleeding',
            'Feeding',
            'Fatigue',
            'Mood changes',
          ],
        ));
      });

      await tester.pumpWidget(
        MaterialApp(
          home: HomeTrackingScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bleeding flow'), findsNothing);
      expect(find.text('Bleeding'), findsNothing);
      expect(find.text('Feeding'), findsNothing);
      expect(find.text('Fatigue'), findsOneWidget);
      expect(find.text('Mood changes'), findsOneWidget);
    });
  });
}
