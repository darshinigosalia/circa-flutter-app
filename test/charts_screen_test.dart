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
import 'package:circa_app/screens/charts/tracker_sparkline_card.dart';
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

  group('TrackerSparklineCard & Row Label Tap', () {
    test('Maps ordinal, numeric BBT, and binary presence logs across month dates', () {
      final trackers = {
        for (final t in ChartTrackerRegistry.trackersForMode(ChartMode.cycle))
          t.id: t,
      };

      final logs = [
        DayLog(
          date: DateTime(2026, 12, 2),
          loggedAt: fixedNow,
          bleedingFlowLevel: 'Light',
          basalBodyTemperature: 36.4,
          intercourseProtected: true,
          symptoms: const {'Cramps': 'Mild'},
        ),
        DayLog(
          date: DateTime(2026, 12, 5),
          loggedAt: fixedNow,
          bleedingFlowLevel: 'Heavy',
          basalBodyTemperature: 36.9,
          symptoms: const {'Cramps': 'Severe'},
        ),
      ];

      final crampsSeries = TrackerSparklineSeries.fromLogs(
        tracker: trackers['cramps']!,
        month: DateTime(2026, 12, 1),
        allLogs: logs,
      );
      expect(crampsSeries.kind, SparklineSeriesKind.ordinal);
      expect(crampsSeries.daysInMonth, 31);
      expect(crampsSeries.loggedCount, 2);
      expect(crampsSeries.points[1].value, 1.0); // Dec 2 -> Mild
      expect(crampsSeries.points[2].value, isNull); // Dec 3 -> unlogged
      expect(crampsSeries.points[4].value, 3.0); // Dec 5 -> Severe

      final bbtSeries = TrackerSparklineSeries.fromLogs(
        tracker: trackers['basal_body_temp']!,
        month: DateTime(2026, 12, 1),
        allLogs: logs,
      );
      expect(bbtSeries.kind, SparklineSeriesKind.numeric);
      expect(bbtSeries.minLabel, '36.4°');
      expect(bbtSeries.maxLabel, '36.9°');
      expect(bbtSeries.points[1].value, 36.4);
      expect(bbtSeries.points[4].value, 36.9);

      final intercourseSeries = TrackerSparklineSeries.fromLogs(
        tracker: trackers['intercourse']!,
        month: DateTime(2026, 12, 1),
        allLogs: logs,
      );
      expect(intercourseSeries.kind, SparklineSeriesKind.binary);
      expect(intercourseSeries.points[0].value, 0.0); // Dec 1 -> unlogged (0)
      expect(intercourseSeries.points[1].value, 1.0); // Dec 2 -> logged (1)
      expect(intercourseSeries.points[4].value, 0.0); // Dec 5 -> unlogged (0)
    });

    testWidgets(
        'Tapping row label opens floating sparkline card, switches rows, scrubs, and dismisses',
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
          symptoms: const {'Cramps': 'Mild'},
          intercourseProtected: true,
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 15),
          loggedAt: fixedNow,
          symptoms: const {'Cramps': 'Severe'},
        ));
      });

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Cramps row label in sticky left column (Cycle mode defaults to Cycle tab)
      await tester.tap(find.byKey(const ValueKey('y_axis_label_cramps')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('tracker_sparkline_card')), findsOneWidget);
      expect(find.text('Cycle · Dec 1 – Dec 15'), findsOneWidget);
      expect(find.text('2 days logged'), findsOneWidget);
      expect(find.text('D1'), findsAtLeastNWidgets(1));
      expect(find.text('D15'), findsAtLeastNWidgets(1));

      // Scrub/tap on the sparkline touch area (far left ~ D1 · Dec 1)
      final touchArea = find.byKey(const ValueKey('sparkline_touch_area'));
      final topLeft = tester.getTopLeft(touchArea);
      await tester.tapAt(topLeft + const Offset(2, 20));
      await tester.pumpAndSettle();
      expect(find.text('D1 · Dec 1 · Mild'), findsOneWidget);

      // Switch to Month tab and verify sparkline syncs to Month (Dec 2026, 1..31)
      await tester.tap(find.byKey(const ValueKey('time_segment_monthly')));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const ValueKey('y_axis_label_cramps')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('tracker_sparkline_card')), findsOneWidget);
      expect(find.text('Dec 2026'), findsAtLeastNWidgets(1));
      expect(find.text('2 days logged'), findsOneWidget);
      expect(find.text('1'), findsAtLeastNWidgets(1));
      expect(find.text('10'), findsAtLeastNWidgets(1));
      expect(find.text('20'), findsAtLeastNWidgets(1));
      expect(find.text('31'), findsAtLeastNWidgets(1));

      // Switch directly to Intercourse row
      await tester.tap(find.byKey(const ValueKey('y_axis_label_intercourse')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tracker_sparkline_card')), findsOneWidget);
      expect(find.text('1 day logged'), findsOneWidget);

      // Close via × button
      await tester.tap(find.byKey(const ValueKey('sparkline_close_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tracker_sparkline_card')), findsNothing);

      // Re-open and dismiss by tapping outside (on the top header cell)
      await tester.tap(find.byKey(const ValueKey('y_axis_label_cramps')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tracker_sparkline_card')), findsOneWidget);

      await tester.tap(find.text('Tracked logs').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('tracker_sparkline_card')), findsNothing);

      await tester.binding.setSurfaceSize(null);
    });

    test('Maps custom DateTimeRange cleanly with evenly spaced X-axis labels', () {
      final trackers = {
        for (final t in ChartTrackerRegistry.trackersForMode(ChartMode.cycle))
          t.id: t,
      };
      final logs = [
        DayLog(
          date: DateTime(2026, 12, 3),
          loggedAt: fixedNow,
          symptoms: const {'Fatigue': 'Moderate'},
        ),
        DayLog(
          date: DateTime(2026, 12, 12),
          loggedAt: fixedNow,
          symptoms: const {'Fatigue': 'Severe'},
        ),
      ];

      final rangeSeries = TrackerSparklineSeries.fromCustomRange(
        tracker: trackers['fatigue']!,
        range: DateTimeRange(
          start: DateTime(2026, 12, 1),
          end: DateTime(2026, 12, 15),
        ),
        allLogs: logs,
      );

      expect(rangeSeries.contextLabel, 'Dec 1 – Dec 15');
      expect(rangeSeries.points.length, 15);
      expect(rangeSeries.loggedCount, 2);
      expect(rangeSeries.xAxisLabels, ['Dec 1', 'Dec 6', 'Dec 10', 'Dec 15']);
      expect(rangeSeries.points[2].value, 2.0); // Dec 3 -> Moderate
      expect(rangeSeries.points[11].value, 3.0); // Dec 12 -> Severe
    });

    testWidgets(
        'Segmented control shows only Cycle, Month, Range evenly across full width',
        (tester) async {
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

      expect(find.text('30 Days'), findsNothing);
      expect(find.text('Cycle'), findsOneWidget);
      expect(find.text('Month'), findsOneWidget);
      expect(find.text('Range'), findsOneWidget);

      final containerWidth = tester
          .getSize(find.byKey(const ValueKey('charts_time_segmented_control')))
          .width;
      // Full width minus 12px horizontal padding on each side (390 - 24 = 366)
      expect(containerWidth, closeTo(366.0, 1.0));

      final cycleW = tester
          .getSize(find.byKey(const ValueKey('time_segment_currentCycle')))
          .width;
      final monthW = tester
          .getSize(find.byKey(const ValueKey('time_segment_monthly')))
          .width;
      final rangeW = tester
          .getSize(find.byKey(const ValueKey('time_segment_customRange')))
          .width;
      expect(cycleW, closeTo(monthW, 0.5));
      expect(monthW, closeTo(rangeW, 0.5));

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'Tapping Range opens circa modal calendar sheet, replaces prompt with selected range, and syncs Charts + sparkline',
        (tester) async {
      await tester.runAsync(() async {
        await storage.saveProfile(UserProfile(
          cycleType: CycleType.periods,
          lastPeriod: DateTime(2026, 12, 1),
          showFertility: true,
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 1),
          loggedAt: fixedNow,
          periodStarted: true,
          bleedingFlowLevel: 'Medium',
        ));
        await storage.saveLog(DayLog(
          date: DateTime(2026, 12, 5),
          loggedAt: fixedNow,
          symptoms: const {'Cramps': 'Moderate'},
        ));
      });

      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        MaterialApp(
          home: ChartsScreen(storage: storage),
        ),
      );
      await tester.pumpAndSettle();

      // Open Range modal calendar sheet
      await tester.tap(find.byKey(const ValueKey('time_segment_customRange')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('circa_calendar_bottom_sheet')), findsOneWidget);
      expect(find.text('Select date range'), findsOneWidget);
      expect(find.text('Tap dates to select start and end dates.'), findsOneWidget);
      // No bleeding/fertile legend or shades in Charts -> Range
      expect(find.text('Fertile window (predicted)'), findsNothing);
      expect(find.text('Period'), findsNothing);

      // Pick Dec 3 -> Dec 12 inside the modal sheet
      final sheet = find.byKey(const ValueKey('circa_calendar_bottom_sheet'));
      await tester.tap(find.descendant(of: sheet, matching: find.text('3')).first);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: sheet, matching: find.text('12')).first);
      await tester.pumpAndSettle();

      expect(find.text('Tap dates to select start and end dates.'), findsNothing);
      expect(find.text('Dec 3 – Dec 12 (10 days)'), findsOneWidget);

      // Confirm range
      await tester.tap(find.text('Apply range'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('circa_calendar_bottom_sheet')), findsNothing);
      expect(find.byKey(const ValueKey('charts_active_range_chip')), findsOneWidget);
      expect(find.text('Dec 3 – Dec 12'), findsOneWidget);

      // Press and hold Cramps row label -> sparkline syncs to Dec 3 – Dec 12
      await tester.longPress(find.byKey(const ValueKey('y_axis_label_cramps')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('tracker_sparkline_card')), findsOneWidget);
      expect(find.text('1 day logged'), findsOneWidget);

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets(
        'Bleeding flow sparkline uses Warm Umber, 3 Y-axis labels, non-duplicated header, and splits unlogged gaps',
        (tester) async {
      final bleedingTracker = ChartTrackerRegistry.trackersForMode(ChartMode.cycle)
          .firstWhere((t) => t.id == 'bleeding_flow');
      expect(bleedingTracker.color, const Color(0xFF5C4B3B));

      // Two separate 5-day period episodes separated by unlogged days (Nov 3 – Dec 31)
      final logs = <DayLog>[
        for (int d = 4; d <= 8; d++)
          DayLog(
            date: DateTime(2026, 11, d),
            loggedAt: fixedNow,
            bleedingFlowLevel: d == 5 ? 'Heavy' : 'Medium',
          ),
        for (int d = 25; d <= 29; d++)
          DayLog(
            date: DateTime(2026, 12, d),
            loggedAt: fixedNow,
            bleedingFlowLevel: d == 29 ? 'Spotting' : 'Light',
          ),
      ];

      final series = TrackerSparklineSeries.fromCustomRange(
        tracker: bleedingTracker,
        range: DateTimeRange(
          start: DateTime(2026, 11, 3),
          end: DateTime(2026, 12, 31),
        ),
        allLogs: logs,
      );

      expect(series.contextLabel, 'Nov 3 – Dec 31');
      expect(series.loggedCount, 10);
      expect(series.minLabel, 'Spotting');
      expect(series.midLabel, 'Medium');
      expect(series.maxLabel, 'Heavy');
      expect(series.contiguousLoggedRuns.length, 2);
      expect(series.contiguousLoggedRuns[0].length, 5);
      expect(series.contiguousLoggedRuns[1].length, 5);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: TrackerSparklineCard(
                series: series,
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bleeding flow'), findsOneWidget);
      expect(find.text('Nov 3 – Dec 31'), findsOneWidget);
      expect(find.text('10 days logged'), findsOneWidget);
      expect(find.text('Nov 3 – Dec 31 · 10 days logged'), findsNothing);
      expect(find.text('Spotting'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('Heavy'), findsOneWidget);
    });
  });
}
