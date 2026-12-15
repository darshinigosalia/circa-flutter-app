import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/screens/charts/chart_tracker_models.dart';
import 'package:circa_app/screens/charts/charts_screen.dart';
import 'package:circa_app/screens/charts/tracker_symbol_painter.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/utils/app_clock.dart';

void main() {
  late Directory tempDir;
  late StorageService storage;
  final fixedNow = DateTime(2026, 12, 15, 10, 0);

  setUp(() async {
    AppClock.setFixedTime(fixedNow);
    tempDir = Directory.systemTemp.createTempSync('circa_charts_test_');
    Hive.init(tempDir.path);
    storage = StorageService(
      boxSuffix: '_charts_test_${DateTime.now().microsecondsSinceEpoch}',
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

  group('ChartTrackerRegistry & Mode Filtering', () {
    test('Cycle mode excludes Feeding and includes all 19 standard trackers', () {
      final cycleTrackers = ChartTrackerRegistry.trackersForMode(ChartMode.cycle);
      expect(cycleTrackers.any((t) => t.id == 'feeding'), isFalse);
      expect(cycleTrackers.length, 19);
    });

    test('Pregnancy mode includes Feeding alongside all standard trackers', () {
      final pregTrackers =
          ChartTrackerRegistry.trackersForMode(ChartMode.pregnancy);
      expect(pregTrackers.any((t) => t.id == 'feeding'), isTrue);
      expect(pregTrackers.length, 20);
    });

    test('All 20 trackers have distinct symbol shapes', () {
      final pregTrackers =
          ChartTrackerRegistry.trackersForMode(ChartMode.pregnancy);
      final shapes = pregTrackers.map((t) => t.shape).toSet();
      expect(shapes.length, 20);
    });

    test('Extracts values for bleeding/spotting, BBT, intercourse, IUD, custom/notes, and feeding',
        () {
      final log = DayLog(
        date: DateTime(2026, 12, 10),
        loggedAt: fixedNow,
        bleedingFlowLevel: 'Medium',
        bleedingFlowColour: 'Bright red',
        dischargeAmount: 'Moderate',
        dischargeColour: 'Clear',
        basalBodyTemperature: 36.7,
        intercourseProtected: true,
        contraceptionType: 'IUD',
        customSymptoms: [CustomSymptom(name: 'Backache', detail: 'Mild')],
        notes: 'Felt rested',
        symptoms: {
          'Cramps': 'Mild',
          'Feeding': 'Breastfeeding',
        },
      );

      final trackers = {
        for (final t in ChartTrackerRegistry.trackersForMode(ChartMode.pregnancy))
          t.id: t,
      };

      expect(trackers['bleeding_flow']!.extractDetail(log),
          'Medium (Bright red)');
      expect(trackers['discharge']!.extractDetail(log), 'Moderate · Clear');
      expect(trackers['basal_body_temp']!.extractDetail(log), '36.7°');
      expect(trackers['intercourse']!.extractDetail(log), 'Protected');
      expect(trackers['contraception_iud']!.extractDetail(log), 'IUD');
      expect(trackers['custom_logs_notes']!.extractDetail(log),
          'Backache: Mild · Felt rested');
      expect(trackers['cramps']!.extractDetail(log), 'Mild');
      expect(trackers['feeding']!.extractDetail(log), 'Breastfeeding');
    });
  });

  group('ChartsScreen Widget Behavior', () {
    testWidgets(
        'Does not lock orientation on enter or dispose',
        (tester) async {
      final orientationCalls = <List<String>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') {
            orientationCalls.add(List<String>.from(call.arguments as List));
          }
          return null;
        },
      );

      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: DateTime(2026, 12, 1),
          showFertility: false,
        ));
      });

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      expect(orientationCalls, isEmpty);

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();

      expect(orientationCalls, isEmpty);

      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'Renders natively in portrait with compact sticky Tracked logs column and no overflow',
        (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: DateTime(2026, 12, 1),
          showFertility: false,
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 4),
          loggedAt: fixedNow,
          basalBodyTemperature: 98.4,
          symptoms: const {'Cramps': 'Mild'},
        ));
      });

      // Portrait surface size
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RotatedBox), findsNothing);
      expect(find.text('Landscape view'), findsNothing);
      expect(tester.takeException(), isNull);

      // Compact sticky Tracked logs column (~115-130px wide)
      final stickyYAxis = find.byWidgetPredicate(
        (w) => w is SizedBox && w.width == 124.0,
      );
      expect(stickyYAxis, findsOneWidget);

      // Open filter drawer in portrait and verify no overflow
      await tester.tap(find.textContaining('Tracked logs ('));
      await tester.pumpAndSettle();
      expect(find.text('Filter tracked logs'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'Basal Body Temp renders logged temperature in cell, keeps thermometer on label/legend, and supports tap inspection',
        (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: DateTime(2026, 12, 1),
          showFertility: false,
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 4),
          loggedAt: fixedNow,
          basalBodyTemperature: 98.4,
        ));
      });

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      // Thermometer symbol appears only in legend + Y-axis (2 times), not in grid cell
      final bbtSymbols = find.byWidgetPredicate(
        (w) =>
            w is TrackerSymbolWidget &&
            w.shape == TrackerSymbolShape.basalBodyTemp,
      );
      expect(bbtSymbols, findsNWidgets(2));

      // Logged temperature value is rendered directly inside the cell
      final tempCellText = find.text('98.4°');
      expect(tempCellText, findsOneWidget);

      // Scroll horizontally to bring the cell into view and tap it
      await tester.ensureVisible(tempCellText);
      await tester.pumpAndSettle();
      await tester.tap(tempCellText);
      await tester.pumpAndSettle();

      expect(find.textContaining('Dec 4'), findsOneWidget);
      // One in cell, one in callout
      expect(find.text('98.4°'), findsNWidgets(2));

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'Uses "Tracked logs" (never "Symptoms"), hides Feeding in Cycle mode, and supports tap inspection',
        (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: DateTime(2026, 12, 1),
          showFertility: false,
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 1),
          loggedAt: fixedNow,
          periodStarted: true,
          bleedingFlowLevel: 'Medium',
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 4),
          loggedAt: fixedNow,
          basalBodyTemperature: 36.7,
          symptoms: const {'Cramps': 'Mild', 'Feeding': 'Breastfeeding'},
        ));
      });

      await tester.binding.setSurfaceSize(const Size(844, 390));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      // Must never show "Symptoms" anywhere on ChartsScreen
      expect(find.textContaining('Symptom'), findsNothing);
      expect(find.textContaining('symptom'), findsNothing);

      // Must show "Tracked logs" tab and Y-axis header
      expect(find.text('Tracked logs'), findsAtLeastNWidgets(2));

      // Feeding must be hidden in Cycle mode
      expect(find.text('Feeding'), findsNothing);

      // Active trackers should appear
      expect(find.text('Bleeding flow'), findsAtLeastNWidgets(1));
      expect(find.text('Cramps'), findsAtLeastNWidgets(1));
      expect(find.text('Basal Body Temp'), findsAtLeastNWidgets(1));

      // Tap a symbol on the grid (e.g., Cramps symbol inside the matrix)
      final crampsSymbol = find.byWidgetPredicate(
        (w) =>
            w is TrackerSymbolWidget && w.shape == TrackerSymbolShape.cramps,
      );
      // Last occurrence is in the matrix grid (earlier ones are in legend & Y-axis)
      await tester.tap(crampsSymbol.last);
      await tester.pumpAndSettle();

      // Callout shows day, tracker name, and logged value
      expect(find.text('Cycle Day 4 · Dec 4'), findsOneWidget);
      expect(find.text('Mild'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'Pregnancy mode includes Feeding and displays pregnancy weeks/days on X-axis',
        (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.periods,
          isPregnant: true,
          lastPeriod: DateTime(2026, 9, 1),
          showFertility: false,
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 14),
          loggedAt: fixedNow,
          symptoms: const {'Feeding': 'Breastfeeding'},
        ));
      });

      await tester.binding.setSurfaceSize(const Size(844, 390));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      // Feeding is shown in Pregnancy mode
      expect(find.text('Feeding'), findsAtLeastNWidgets(1));

      // Pregnancy weeks/days label on X-axis (Sep 1 -> Dec 14 is 104 days = W14·D6)
      expect(find.text('W14·D6'), findsOneWidget);

      // Tap Feeding symbol in grid to inspect
      final feedingSymbol = find.byWidgetPredicate(
        (w) =>
            w is TrackerSymbolWidget && w.shape == TrackerSymbolShape.feeding,
      );
      await tester.ensureVisible(feedingSymbol.last);
      await tester.pumpAndSettle();
      await tester.tap(feedingSymbol.last);
      await tester.pumpAndSettle();

      expect(find.text('Week 14, Day 6 · Dec 14'), findsOneWidget);
      expect(find.text('Breastfeeding'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('Filter panel toggles tracker rows on Y-axis', (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: DateTime(2026, 12, 1),
          showFertility: false,
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 2),
          loggedAt: fixedNow,
          symptoms: const {'Cramps': 'Moderate', 'Fatigue': 'Mild'},
        ));
      });

      await tester.binding.setSurfaceSize(const Size(844, 390));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      // Open filter drawer
      await tester.tap(find.textContaining('Tracked logs ('));
      await tester.pumpAndSettle();

      expect(find.text('Filter tracked logs'), findsOneWidget);

      // Clear all trackers
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('No tracked logs selected'), findsOneWidget);

      // Show all trackers
      await tester.tap(find.text('Show all'));
      await tester.pumpAndSettle();
      expect(find.text('Bleeding flow'), findsAtLeastNWidgets(1));
      expect(find.text('Basal Body Temp'), findsAtLeastNWidgets(1));

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('Menopause mode renders clean placeholder state', (tester) async {
      await tester.binding.setSurfaceSize(const Size(844, 390));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(
            storage: storage,
            modeOverride: ChartMode.menopause,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Menopause mode charts'), findsOneWidget);
      expect(find.text('Hot flashes'), findsOneWidget);
      expect(find.text('Night sweats'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });
  });
}
