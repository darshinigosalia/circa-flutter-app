import 'package:flutter_test/flutter_test.dart';
import 'package:circa_app/models/day_log.dart';
import 'package:circa_app/models/user_profile.dart';
import 'package:circa_app/models/cycle_type.dart';
import 'package:circa_app/services/storage_service.dart';
import 'package:circa_app/models/pregnancy_outcome.dart';
import 'package:circa_app/utils/cycle_math.dart';
import 'package:circa_app/utils/cycle_extractor.dart';
import 'package:circa_app/utils/pregnancy_math.dart';
import 'package:hive/hive.dart';
import 'dart:io';

void main() {
  group('1. Core Definitions - Inclusive Period Days', () {
    test('All dates from period_start (x) to period_end (y) inclusive are period days', () {
      final now = DateTime(2026, 1, 1);
      final logs = [
        DayLog(date: DateTime(2026, 1, 1), loggedAt: now, periodStarted: true),
        DayLog(date: DateTime(2026, 1, 5), loggedAt: now, periodEnded: true),
      ];

      // Days 1 to 5 should all be marked as recorded period days
      for (int day = 1; day <= 5; day++) {
        expect(
          CycleMath.isRecordedPeriodDay(DateTime(2026, 1, day), logs),
          isTrue,
          reason: 'Day $day should be recorded period day',
        );
      }

      // Day 6 is not a period day
      expect(
        CycleMath.isRecordedPeriodDay(DateTime(2026, 1, 6), logs),
        isFalse,
      );
    });
  });

  group('2. Logging Rules', () {
    test('Only period_start (x) logged, no period_end -> only day x is treated as period day', () {
      final now = DateTime(2026, 1, 1);
      final logs = [
        DayLog(date: DateTime(2026, 1, 1), loggedAt: now, periodStarted: true),
      ];

      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 1, 1), logs), isTrue);
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 1, 2), logs), isFalse);
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 1, 3), logs), isFalse);
    });

    test('period_start (x) logged, no end, new period_start (y) logged later -> day x remains 1-day period, day y starts new period', () {
      final now = DateTime(2026, 1, 1);
      final logs = [
        DayLog(date: DateTime(2026, 1, 1), loggedAt: now, periodStarted: true),
        DayLog(date: DateTime(2026, 1, 29), loggedAt: now, periodStarted: true),
        DayLog(date: DateTime(2026, 2, 3), loggedAt: now, periodEnded: true), // Cycle 2 ended on Feb 3 (34th day from Jan 1)
      ];

      // Day 1 is true
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 1, 1), logs), isTrue);
      // Days 2 to 28 are false (no backfilling for Cycle 1)
      for (int day = 2; day <= 28; day++) {
        expect(
          CycleMath.isRecordedPeriodDay(DateTime(2026, 1, day), logs),
          isFalse,
          reason: 'Jan $day should not be a period day',
        );
      }

      // Cycle 2: Jan 29 to Feb 3 inclusive should be true
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 1, 29), logs), isTrue);
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 1, 30), logs), isTrue);
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 2, 3), logs), isTrue);
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 2, 4), logs), isFalse);
    });
  });

  group('3. Cycle Lengths & Period Lengths Extraction (Section 4)', () {
    test('Extracts exact cycle lengths (28, 29) and period lengths (5, 6, 6) from Section 4 example', () {
      final now = DateTime(2026, 1, 1);
      // Cycle 1: Day 1 to Day 5
      // Cycle 2: Day 29 to Day 34
      // Cycle 3: Day 58 to Day 63
      final base = DateTime(2026, 1, 1);
      final logs = [
        DayLog(date: base, loggedAt: now, periodStarted: true), // Day 1
        DayLog(date: base.add(const Duration(days: 4)), loggedAt: now, periodEnded: true), // Day 5
        DayLog(date: base.add(const Duration(days: 28)), loggedAt: now, periodStarted: true), // Day 29
        DayLog(date: base.add(const Duration(days: 33)), loggedAt: now, periodEnded: true), // Day 34
        DayLog(date: base.add(const Duration(days: 57)), loggedAt: now, periodStarted: true), // Day 58
        DayLog(date: base.add(const Duration(days: 62)), loggedAt: now, periodEnded: true), // Day 63
      ];

      final cycles = CycleExtractor.extractCycles(logs); // newest first
      expect(cycles.length, 3);

      final chronological = cycles.reversed.toList();

      // Cycle 1
      expect(chronological[0].number, 1);
      expect(chronological[0].length, 28); // 29 - 1
      expect(chronological[0].periodLength, 5); // Day 1 to 5 inclusive

      // Cycle 2
      expect(chronological[1].number, 2);
      expect(chronological[1].length, 29); // 58 - 29
      expect(chronological[1].periodLength, 6); // Day 29 to 34 inclusive

      // Cycle 3 (in progress / latest)
      expect(chronological[2].number, 3);
      expect(chronological[2].length, isNull); // current cycle, not ended by next cycle start yet
      expect(chronological[2].periodLength, 6); // Day 58 to 63 inclusive
    });
  });

  group('4. Predictions & Estimation Logic (Section 5)', () {
    test('< 3 cycles logged -> uses fixed defaults: cycle length = 28, period length = 4', () {
      final now = DateTime(2026, 1, 1);
      final base = DateTime(2026, 1, 1);
      
      // 1 cycle
      final logs1 = [
        DayLog(date: base, loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 6)), loggedAt: now, periodEnded: true),
      ];
      expect(CycleExtractor.calculatePredictedCycleLength(logs1), 28);
      expect(CycleExtractor.calculatePredictedPeriodLength(logs1), 4);

      // 2 cycles
      final logs2 = [
        ...logs1,
        DayLog(date: base.add(const Duration(days: 35)), loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 42)), loggedAt: now, periodEnded: true),
      ];
      expect(CycleExtractor.calculatePredictedCycleLength(logs2), 28);
      expect(CycleExtractor.calculatePredictedPeriodLength(logs2), 4);
    });

    test('>= 3 valid completed cycles logged -> uses Medians (exact odd & average even)', () {
      final now = DateTime(2026, 1, 1);
      final base = DateTime(2026, 1, 1);
      final logs = [
        // Cycle 1: start day 0, end day 4 (period length 5, cycle gap 28)
        DayLog(date: base, loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 4)), loggedAt: now, periodEnded: true),
        // Cycle 2: start day 28, end day 33 (period length 6, cycle gap 29)
        DayLog(date: base.add(const Duration(days: 28)), loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 33)), loggedAt: now, periodEnded: true),
        // Cycle 3: start day 57, end day 62 (period length 6, cycle gap 31)
        DayLog(date: base.add(const Duration(days: 57)), loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 62)), loggedAt: now, periodEnded: true),
        // Cycle 4 (ongoing): start day 88
        DayLog(date: base.add(const Duration(days: 88)), loggedAt: now, periodStarted: true),
      ];

      // 3 valid completed cycles: [28, 29, 31] -> Median = 29
      expect(CycleExtractor.calculatePredictedCycleLength(logs), 29);
      // Period lengths: [5, 6, 6] -> Median = 6
      expect(CycleExtractor.calculatePredictedPeriodLength(logs), 6);

      // Add Cycle 5 (ongoing) so 4 valid completed cycles: [28, 29, 31, 32] -> Median = (29+31)/2 = 30
      final logsEven = [
        ...logs,
        DayLog(date: base.add(const Duration(days: 120)), loggedAt: now, periodStarted: true),
      ];
      expect(CycleExtractor.calculatePredictedCycleLength(logsEven), 30);
    });

    test('Ongoing/incomplete 3rd cycle does NOT count as a completed cycle for cycleLength', () {
      final now = DateTime(2026, 1, 1);
      final base = DateTime(2026, 1, 1);
      final logs = [
        // Cycle 1: complete (gap 28)
        DayLog(date: base, loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 4)), loggedAt: now, periodEnded: true),
        // Cycle 2: complete (gap 30)
        DayLog(date: base.add(const Duration(days: 28)), loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 33)), loggedAt: now, periodEnded: true),
        // Cycle 3: incomplete (only start day 58, no end date)
        DayLog(date: base.add(const Duration(days: 58)), loggedAt: now, periodStarted: true),
      ];

      // Only 2 completed cycles -> falls back to UserProfile.cycleLengthInDays (or 28)
      expect(CycleExtractor.calculatePredictedCycleLength(logs), 28);
      expect(CycleExtractor.calculatePredictedCycleLength(logs, fallbackCycleLength: 31), 31);
      // 3 recorded periods (2 explicit + 1 ongoing) -> periodLength uses 4 when < 3 durations
      expect(CycleExtractor.calculatePredictedPeriodLength(logs), 4);
    });

    test('Anomalous cycles and >60 day gaps are excluded from baseline prediction math', () {
      final now = DateTime(2026, 1, 1);
      final base = DateTime(2026, 1, 1);
      final logs = [
        // Cycle 1: gap 28 (valid)
        DayLog(date: base, loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 4)), loggedAt: now, periodEnded: true),
        // Cycle 2: gap 29 (anomalous -> excluded)
        DayLog(date: base.add(const Duration(days: 28)), loggedAt: now, periodStarted: true, anomalousCycle: true, anomalousReason: 'Stress'),
        DayLog(date: base.add(const Duration(days: 33)), loggedAt: now, periodEnded: true),
        // Cycle 3: gap 30 (valid)
        DayLog(date: base.add(const Duration(days: 57)), loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 62)), loggedAt: now, periodEnded: true),
        // Cycle 4: gap 80 (> 60 days -> excluded)
        DayLog(date: base.add(const Duration(days: 87)), loggedAt: now, periodStarted: true),
        DayLog(date: base.add(const Duration(days: 92)), loggedAt: now, periodEnded: true),
        // Cycle 5: gap 32 (valid)
        DayLog(date: base.add(const Duration(days: 167)), loggedAt: now, periodStarted: true),
        // Cycle 6 (ongoing): start day 199
        DayLog(date: base.add(const Duration(days: 199)), loggedAt: now, periodStarted: true),
      ];

      // Valid completed gaps: [28, 30, 32] -> Median = 30
      expect(CycleExtractor.calculatePredictedCycleLength(logs), 30);
    });
  });

  group('5. Storage & Onboarding Seeding', () {
    late Directory tempDir;
    late StorageService storage;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('circa_test_seed_');
      Hive.init(tempDir.path);
      storage = StorageService(boxSuffix: '_spec_test');
      await storage.init();
      await storage.clearAllData();
    });

    tearDown(() async {
      Hive.resetAdapters();
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('seedFromOnboarding seeds full period range of DayLogs with start and end', () async {
      final date = DateTime(2026, 5, 10);
      final profile = UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: date,
        periodLengthInDays: 4,
        showFertility: false,
      );

      await storage.seedFromOnboarding(profile);

      final allLogs = storage.getAllLogs();
      expect(allLogs.length, 4);
      expect(allLogs.first.date, date);
      expect(allLogs.first.periodStarted, isTrue);
      expect(allLogs.first.periodEnded, isFalse);
      expect(allLogs.first.bleedingFlowLevel, 'Medium');

      expect(allLogs.last.date, DateTime(2026, 5, 13));
      expect(allLogs.last.periodStarted, isFalse);
      expect(allLogs.last.periodEnded, isTrue);
      expect(allLogs.last.bleedingFlowLevel, 'Medium');
    });
  });

  group('6. Non-Modulo Cycle Day & Logged-Only Menstrual Phase', () {
    test('getDayInCycle continues counting past cycleLengthInDays without modulo wrap', () {
      final lmp = DateTime(2026, 11, 5);
      expect(CycleMath.getDayInCycle(lmp, DateTime(2026, 11, 5), 28), 1);
      expect(CycleMath.getDayInCycle(lmp, DateTime(2026, 12, 3), 28), 29);
      expect(CycleMath.getDayInCycle(lmp, DateTime(2026, 12, 4), 28), 30);
      expect(CycleMath.getDayInCycle(lmp, DateTime(2026, 12, 9), 28), 35);
      expect(CycleMath.getDayInCycle(lmp, DateTime(2026, 12, 19), 28), 45);
    });

    test('getActiveCycleStart selects most recent logged periodStart <= focusedDate and falls back only when no logs exist', () {
      final now = DateTime(2026, 12, 11);
      final logs = [
        DayLog(date: DateTime(2026, 10, 8), loggedAt: now, periodStarted: true),
        DayLog(date: DateTime(2026, 11, 5), loggedAt: now, periodStarted: true),
      ];

      expect(
        CycleMath.getActiveCycleStart(DateTime(2026, 12, 3), logs),
        DateTime(2026, 11, 5),
      );
      expect(
        CycleMath.getActiveCycleStart(DateTime(2026, 10, 20), logs),
        DateTime(2026, 10, 8),
      );
      expect(
        CycleMath.getActiveCycleStart(DateTime(2026, 10, 1), logs),
        isNull,
      );
      expect(
        CycleMath.getActiveCycleStart(
          DateTime(2026, 12, 3),
          const [],
          fallbackLastPeriod: DateTime(2026, 11, 5),
        ),
        DateTime(2026, 11, 5),
      );
    });

    test('getPhase respects recorded period days, shorter periodEnded, and keeps late cycles in Luteal', () {
      expect(
        CycleMath.getPhase(1, 28, 4, isRecordedPeriodDay: true).name,
        'Menstrual',
      );
      expect(
        CycleMath.getPhase(2, 28, 4, isRecordedPeriodDay: false, hasShorterPeriodEnded: false).name,
        'Menstrual',
      );
      expect(
        CycleMath.getPhase(2, 28, 4, isRecordedPeriodDay: false, hasShorterPeriodEnded: true).name,
        'Follicular',
      );

      final latePhase = CycleMath.getPhase(35, 28, 4, isRecordedPeriodDay: false, hasShorterPeriodEnded: true);
      expect(latePhase.name, 'Luteal');
      expect(latePhase.note, 'Period expected — log when it starts.');
    });

    test('getPeriodStarts groups bleeding (Light/Medium/Heavy) within 14 days and starts new cycle at >= 15 days', () {
      final now = DateTime(2027, 1, 9);
      final logs = [
        DayLog(date: DateTime(2026, 11, 5), loggedAt: now, periodStarted: true, bleedingFlowLevel: 'Medium'),
        DayLog(date: DateTime(2026, 11, 6), loggedAt: now, bleedingFlowLevel: 'Heavy'),
        DayLog(date: DateTime(2026, 11, 19), loggedAt: now, bleedingFlowLevel: 'Light'), // 14 days after Nov 5 -> same episode
        DayLog(date: DateTime(2026, 12, 10), loggedAt: now, bleedingFlowLevel: 'Spotting'), // Spotting does NOT start a period
        DayLog(date: DateTime(2027, 1, 9), loggedAt: now, bleedingFlowLevel: 'Medium'), // 65 days after Nov 5 -> new Cycle Day 1
        DayLog(date: DateTime(2027, 1, 10), loggedAt: now, bleedingFlowLevel: 'Light'), // 1 day after Jan 9 -> same episode
      ];

      final starts = CycleMath.getPeriodStarts(logs);
      expect(starts, [DateTime(2026, 11, 5), DateTime(2027, 1, 9)]);

      expect(
        CycleMath.getActiveCycleStart(DateTime(2027, 1, 8), logs),
        DateTime(2026, 11, 5),
      );
      expect(
        CycleMath.getActiveCycleStart(DateTime(2027, 1, 9), logs),
        DateTime(2027, 1, 9),
      );
      expect(
        CycleMath.getDayInCycle(DateTime(2027, 1, 9), DateTime(2027, 1, 9), 28),
        1,
      );
      expect(
        CycleMath.getDayInCycle(DateTime(2027, 1, 9), DateTime(2027, 1, 10), 28),
        2,
      );
      // Outlier 65-day gap with < 3 cycles uses default 28 days
      expect(CycleExtractor.calculatePredictedCycleLength(logs), 28);
    });
  });

  group('7. Biologically Grounded Edge Cases & Strict Mode Isolation', () {
    test('DST-safe daysBetween and addDays across spring-forward and fall-back', () {
      // US DST spring-forward: 2026-03-08, fall-back: 2026-11-01
      final beforeSpring = DateTime(2026, 3, 7, 23, 30);
      final afterSpring = DateTime(2026, 3, 9, 1, 15);
      expect(CycleMath.daysBetween(beforeSpring, afterSpring), 2);
      expect(CycleMath.addDays(beforeSpring, 2), DateTime(2026, 3, 9));

      final beforeFall = DateTime(2026, 10, 31, 12, 0);
      final afterFall = DateTime(2026, 11, 2, 12, 0);
      expect(CycleMath.daysBetween(beforeFall, afterFall), 2);
      expect(CycleMath.addDays(beforeFall, 2), DateTime(2026, 11, 2));
    });

    test('Bleeding detection includes Moderate, excludes Spotting alone and postpartum Lochia', () {
      final now = DateTime(2026, 4, 1);
      final logs = [
        DayLog(date: DateTime(2026, 4, 1), loggedAt: now, bleedingFlowLevel: 'Moderate'),
        DayLog(date: DateTime(2026, 4, 2), loggedAt: now, bleedingFlowLevel: 'Spotting'),
        DayLog(date: DateTime(2026, 4, 3), loggedAt: now, bleedingFlowLevel: 'Heavy', symptoms: {'Lochia (bleeding)': 'Heavy'}),
        DayLog(date: DateTime(2026, 4, 4), loggedAt: now, bleedingFlowLevel: 'Lochia'),
      ];

      expect(CycleMath.isPeriodBleedingLog(logs[0]), isTrue);
      expect(CycleMath.isPeriodBleedingLog(logs[1]), isFalse);
      expect(CycleMath.isPeriodBleedingLog(logs[2]), isFalse);
      expect(CycleMath.isPeriodBleedingLog(logs[3]), isFalse);

      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 4, 1), logs), isTrue);
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 4, 2), logs), isFalse);
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 4, 3), logs), isFalse);
      expect(CycleMath.isRecordedPeriodDay(DateTime(2026, 4, 4), logs), isFalse);
    });

    test('Overdue countdown, predictedPeriodDates, and variability window', () {
      final lmp = DateTime(2026, 10, 1);
      final nextStart = CycleMath.getNextPeriod(lmp, DateTime(2026, 11, 2), 28);
      expect(nextStart, DateTime(2026, 10, 29)); // Never auto-advances past overdue date

      expect(CycleMath.formatPeriodCountdown(DateTime(2026, 10, 27), nextStart), 'in 2 days');
      expect(CycleMath.formatPeriodCountdown(DateTime(2026, 10, 29), nextStart), 'Expected today');
      expect(CycleMath.formatPeriodCountdown(DateTime(2026, 11, 2), nextStart), '4 days past expected');

      final predicted = CycleMath.getPredictedPeriodDates(lmp, 28, 4);
      expect(predicted, [
        DateTime(2026, 10, 29),
        DateTime(2026, 10, 30),
        DateTime(2026, 10, 31),
        DateTime(2026, 11, 1),
      ]);
    });

    test('Ovulation day clamping, 5-day fertile window, and showFertility suppression', () {
      expect(CycleMath.getOvulationDay(28), 14);
      expect(CycleMath.getOvulationDay(20), 8); // Clamped to >= 8
      expect(CycleMath.getOvulationDay(35), 21);

      final lmp = DateTime(2026, 5, 1);
      // For 28-day cycle, ovDay = 14 -> fertile window is Cycle Days 11..15 (May 11..May 15)
      expect(CycleMath.isFertileWindow(DateTime(2026, 5, 10), lmp, 28), isFalse);
      expect(CycleMath.isFertileWindow(DateTime(2026, 5, 11), lmp, 28), isTrue);
      expect(CycleMath.isFertileWindow(DateTime(2026, 5, 15), lmp, 28), isTrue);
      expect(CycleMath.isFertileWindow(DateTime(2026, 5, 16), lmp, 28), isFalse);

      expect(CycleMath.getPhase(11, 28, 4, showFertility: true).name, 'Ovulation');
      expect(CycleMath.getPhase(11, 28, 4, showFertility: false).note, 'Mid-cycle phase.');
      expect(CycleMath.getPhase(10, 28, 4, hasShorterPeriodEnded: true).name, 'Follicular');
      expect(CycleMath.getPhase(16, 28, 4).name, 'Luteal');
    });

    test('Strict mode isolation: noPeriods anchor, pregnancy math, and postpartum StorageService guard', () async {
      // No-periods anchor status
      final anchorStatus = CycleMath.getAnchorStatus(DateTime(2026, 1, 1), 28, DateTime(2026, 1, 29));
      expect(anchorStatus.dayInInterval, 1);
      expect(anchorStatus.daysUntilNext, 28);

      // Pregnancy math
      final lmp = DateTime(2026, 1, 1);
      final elapsed = PregnancyMath.getElapsedDays(lmp, DateTime(2026, 4, 15));
      expect(elapsed, 104);
      expect(PregnancyMath.formatGestationalAge(elapsed), '14 weeks, 6 days');
      expect(PregnancyMath.getTrimester(PregnancyMath.getWeeks(elapsed)), 'Second');
      expect(PregnancyMath.getDueDate(lmp), DateTime(2026, 10, 8));

      // Postpartum StorageService isolation: saving a bleeding log must NOT overwrite lastPeriod
      final tempDir = Directory.systemTemp.createTempSync('circa_isolation_test_');
      Hive.init(tempDir.path);
      final isolatedStorage = StorageService(boxSuffix: '_isolation_test');
      await isolatedStorage.init();
      await isolatedStorage.clearAllData();

      await isolatedStorage.saveProfile(UserProfile(
        cycleType: CycleType.periods,
        lastPeriod: DateTime(2026, 1, 1),
        showFertility: false,
        pregnancyOutcome: PregnancyOutcome.postpartum,
      ));

      await isolatedStorage.saveLog(DayLog(
        date: DateTime(2026, 10, 15),
        loggedAt: DateTime(2026, 10, 15),
        bleedingFlowLevel: 'Heavy',
      ));

      expect(isolatedStorage.profile?.lastPeriod, DateTime(2026, 1, 1));
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('buildTimelineShading computes recorded, predicted period, and 5-day fertile windows across full timeline', () {
      final now = DateTime(2026, 12, 17);
      final logs = [
        // Nov 2026 cycle: Nov 1 - Nov 4
        DayLog(date: DateTime(2026, 11, 1), loggedAt: now, periodStarted: true, bleedingFlowLevel: 'Medium'),
        DayLog(date: DateTime(2026, 11, 4), loggedAt: now, periodEnded: true),
        // Dec 2026 cycle: Dec 1 - Dec 4
        DayLog(date: DateTime(2026, 12, 1), loggedAt: now, periodStarted: true, bleedingFlowLevel: 'Medium'),
        DayLog(date: DateTime(2026, 12, 4), loggedAt: now, periodEnded: true),
      ];

      final shading = CycleMath.buildTimelineShading(
        allLogs: logs,
        fallbackLastPeriod: DateTime(2026, 12, 1),
        cycleLengthInDays: 28,
        periodLengthInDays: 4,
        today: now,
        rangeStart: DateTime(2026, 11, 1),
        rangeEnd: DateTime(2027, 1, 31),
        showFertility: true,
      );

      // Recorded period days in Nov and Dec
      expect(shading.isRecordedPeriod(DateTime(2026, 11, 2)), isTrue);
      expect(shading.isRecordedPeriod(DateTime(2026, 12, 3)), isTrue);

      // Nov 2026 fertile window (Nov 1 + 10..14 = Nov 11..Nov 15)
      expect(shading.isFertile(DateTime(2026, 11, 10)), isFalse);
      expect(shading.isFertile(DateTime(2026, 11, 11)), isTrue);
      expect(shading.isFertile(DateTime(2026, 11, 15)), isTrue);
      expect(shading.isFertile(DateTime(2026, 11, 16)), isFalse);

      // Dec 2026 fertile window (Dec 11..Dec 15)
      expect(shading.isFertile(DateTime(2026, 12, 11)), isTrue);
      expect(shading.isFertile(DateTime(2026, 12, 15)), isTrue);

      // Future predicted period (Dec 29..Jan 1) & future fertile window (Jan 8..Jan 12)
      expect(shading.isPredictedPeriod(DateTime(2026, 12, 29)), isTrue);
      expect(shading.isPredictedPeriod(DateTime(2027, 1, 1)), isTrue);
      expect(shading.isPredictedPeriod(DateTime(2027, 1, 2)), isFalse);
      expect(shading.isFertile(DateTime(2027, 1, 8)), isTrue);
      expect(shading.isFertile(DateTime(2027, 1, 12)), isTrue);

      // When showFertility is false, fertileDays is empty while period days remain active
      final noFertile = CycleMath.buildTimelineShading(
        allLogs: logs,
        fallbackLastPeriod: DateTime(2026, 12, 1),
        cycleLengthInDays: 28,
        periodLengthInDays: 4,
        today: now,
        rangeStart: DateTime(2026, 11, 1),
        rangeEnd: DateTime(2027, 1, 31),
        showFertility: false,
      );
      expect(noFertile.fertileDays, isEmpty);
      expect(noFertile.isRecordedPeriod(DateTime(2026, 11, 2)), isTrue);
      expect(noFertile.isPredictedPeriod(DateTime(2026, 12, 29)), isTrue);
    });
  });
}
