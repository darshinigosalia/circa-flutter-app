import '../models/day_log.dart';
import 'cycle_math.dart';

class CycleData {
  final int number;
  final DateTime startDate;
  final DateTime? endDate;
  final int? length;
  final DateTime? periodEndDate;
  final int? periodLength;
  final int bleedingDays;
  final bool anomalous;
  final String? anomalousReason;
  final List<DayLog> logs;

  CycleData({
    required this.number,
    required this.startDate,
    this.endDate,
    this.length,
    this.periodEndDate,
    this.periodLength,
    required this.bleedingDays,
    required this.anomalous,
    this.anomalousReason,
    required this.logs,
  });
}

class CycleExtractor {
  static const int normalCycleLengthDays = 28;
  static const int normalPeriodLengthDays = 4;
  static const int minPhysiologicalCycleDays = 15;
  static const int maxPhysiologicalCycleDays = 60;
  static const int defaultRollingWindow = 12;

  static List<CycleData> extractCycles(List<DayLog> allLogs) {
    // allLogs must be sorted chronologically
    final sorted = List<DayLog>.from(allLogs)..sort((a, b) => a.date.compareTo(b.date));

    // Find all period start dates (explicit periodStarted or qualifying bleeding >= 15 days apart)
    final startDates = CycleMath.getPeriodStarts(sorted);
    if (startDates.isEmpty) return [];

    final List<CycleData> cycles = [];

    for (int i = 0; i < startDates.length; i++) {
      final startDate = startDates[i];
      final nextStartDate = (i + 1 < startDates.length) ? startDates[i + 1] : null;

      // Cycle end date (day before next start) and cycle length
      final DateTime? cycleEndDate =
          nextStartDate != null ? CycleMath.addDays(nextStartDate, -1) : null;
      final int? cycleLength = (nextStartDate != null)
          ? CycleMath.daysBetween(startDate, nextStartDate)
          : null;

      // Find logs belonging to this cycle
      final cycleLogs = sorted.where((l) {
        final d = CycleMath.normalizeDate(l.date);
        if (d.isBefore(startDate)) return false;
        if (nextStartDate != null && !d.isBefore(nextStartDate)) return false;
        return true;
      }).toList();

      final startLog = cycleLogs.where((l) {
        return CycleMath.normalizeDate(l.date).isAtSameMomentAs(startDate);
      }).firstOrNull;

      // Find first explicit periodEnded for this cycle (on/after startDate and before nextStartDate)
      final endLog = cycleLogs.where((l) => l.periodEnded).firstOrNull;
      final DateTime? periodEndDate =
          (endLog != null) ? CycleMath.normalizeDate(endLog.date) : null;

      final int? periodLength = (periodEndDate != null)
          ? (CycleMath.daysBetween(startDate, periodEndDate) + 1)
          : null;

      final isAnomalous = cycleLogs.any(
        (l) =>
            l.anomalousCycle ||
            (l.anomalousReason != null && l.anomalousReason!.trim().isNotEmpty),
      );
      final reason = startLog?.anomalousReason ??
          cycleLogs
              .where((l) => l.anomalousReason != null && l.anomalousReason!.trim().isNotEmpty)
              .firstOrNull
              ?.anomalousReason;

      cycles.add(CycleData(
        number: i + 1,
        startDate: startDate,
        endDate: cycleEndDate,
        length: cycleLength,
        periodEndDate: periodEndDate,
        periodLength: periodLength,
        bleedingDays: _countBleedingDays(startDate, periodEndDate, cycleLogs),
        anomalous: isAnomalous,
        anomalousReason: reason,
        logs: cycleLogs,
      ));
    }

    // Reverse so the newest cycle is first
    return cycles.reversed.toList();
  }

  static int _countBleedingDays(
    DateTime startDate,
    DateTime? periodEndDate,
    List<DayLog> cycleLogs,
  ) {
    final Set<String> bleedingDayKeys = {};

    // 1. Add start date
    bleedingDayKeys.add(_dateKey(startDate));

    // 2. If closed span, add all dates from startDate to periodEndDate inclusive
    if (periodEndDate != null && !periodEndDate.isBefore(startDate)) {
      DateTime cur = startDate;
      while (!cur.isAfter(periodEndDate)) {
        bleedingDayKeys.add(_dateKey(cur));
        cur = CycleMath.addDays(cur, 1);
      }
    }

    // 3. Add any other logs with qualifying period bleeding or explicit period flags
    // (excludes Spotting alone and postpartum Lochia).
    for (final log in cycleLogs) {
      if (CycleMath.isPeriodBleedingLog(log) ||
          (log.periodEnded && !CycleMath.isLochiaLog(log))) {
        bleedingDayKeys.add(_dateKey(log.date));
      }
    }

    return bleedingDayKeys.length;
  }

  static String _dateKey(DateTime d) => "${d.year}-${d.month}-${d.day}";

  /// Returns valid completed cycle lengths in chronological order (oldest -> newest),
  /// capped to the most recent [maxWindow] cycles.
  /// - Only completed cycles (`length != null`) are included; ongoing current cycle is excluded.
  /// - Excludes cycles flagged as anomalous (`anomalousCycle` or `anomalousReason`)
  ///   and non-physiological gaps (< 15 or > 60 days), unless the user has no
  ///   non-anomalous cycles at all.
  static List<int> getValidCompletedCycleLengths(
    List<DayLog> allLogs, {
    int maxWindow = defaultRollingWindow,
  }) {
    final chronological = extractCycles(allLogs).reversed.toList();
    final completed = chronological.where((c) => c.length != null).toList();
    if (completed.isEmpty) return [];

    final nonAnomalous = completed.where((c) => !c.anomalous).toList();
    final physiological = nonAnomalous
        .where((c) =>
            c.length! >= minPhysiologicalCycleDays &&
            c.length! <= maxPhysiologicalCycleDays)
        .map((c) => c.length!)
        .toList();

    List<int> selected;
    if (nonAnomalous.isNotEmpty) {
      selected = physiological;
    } else {
      // User has no non-anomalous cycles: fall back to physiological gaps,
      // or all completed cycles if none fall within 15-60 days.
      final fallbackPhys = completed
          .where((c) =>
              c.length! >= minPhysiologicalCycleDays &&
              c.length! <= maxPhysiologicalCycleDays)
          .map((c) => c.length!)
          .toList();
      selected = fallbackPhys.isNotEmpty
          ? fallbackPhys
          : completed.map((c) => c.length!).toList();
    }

    if (selected.length > maxWindow) {
      return selected.sublist(selected.length - maxWindow);
    }
    return selected;
  }

  /// Calculates predicted cycle length from completed historical cycles:
  /// - < 3 valid completed cycles: returns [fallbackCycleLength] (default 28).
  /// - >= 3 valid completed cycles: returns median of the most recent up to
  ///   [maxWindow] valid completed cycles.
  static int calculatePredictedCycleLength(
    List<DayLog> allLogs, {
    int fallbackCycleLength = normalCycleLengthDays,
    int maxWindow = defaultRollingWindow,
  }) {
    final validLengths = getValidCompletedCycleLengths(allLogs, maxWindow: maxWindow);
    if (validLengths.length < 3) {
      return fallbackCycleLength;
    }
    return _median(validLengths);
  }

  /// Computes a soft variability window (± days) around predicted cycle length.
  /// - < 3 valid completed cycles: returns ±2 days.
  /// - >= 3 valid completed cycles: returns MAD (median absolute deviation)
  ///   clamped to [1, 7] days.
  static int calculateCycleVariabilityDays(
    List<DayLog> allLogs, {
    int maxWindow = defaultRollingWindow,
  }) {
    final validLengths = getValidCompletedCycleLengths(allLogs, maxWindow: maxWindow);
    if (validLengths.length < 3) {
      return 2;
    }
    final med = _median(validLengths);
    final deviations = validLengths.map((len) => (len - med).abs()).toList();
    final mad = _median(deviations);
    return mad.clamp(1, 7);
  }

  /// Calculates predicted period length:
  /// - < 3 recorded periods: returns [fallbackPeriodLength] (default 4).
  /// - >= 3 recorded periods: returns median duration of recorded periods,
  ///   clamped to 2–10 days.
  static int calculatePredictedPeriodLength(
    List<DayLog> allLogs, {
    int fallbackPeriodLength = normalPeriodLengthDays,
  }) {
    final chronologicalCycles = extractCycles(allLogs).reversed.toList();
    if (chronologicalCycles.length < 3) {
      return fallbackPeriodLength;
    }

    final nonAnomalous = chronologicalCycles.where((c) => !c.anomalous).toList();
    final pool = nonAnomalous.isNotEmpty ? nonAnomalous : chronologicalCycles;

    final periodLengths = <int>[];
    for (final cycle in pool) {
      if (cycle.periodLength != null) {
        periodLengths.add(cycle.periodLength!);
      } else if (cycle.bleedingDays >= 2) {
        periodLengths.add(cycle.bleedingDays);
      }
    }

    if (periodLengths.length < 3) {
      // If filtering anomalous left < 3, check all cycles if we haven't already
      if (nonAnomalous.isNotEmpty && nonAnomalous.length < chronologicalCycles.length) {
        final allLengths = <int>[];
        for (final cycle in chronologicalCycles) {
          if (cycle.periodLength != null) {
            allLengths.add(cycle.periodLength!);
          } else if (cycle.bleedingDays >= 2) {
            allLengths.add(cycle.bleedingDays);
          }
        }
        if (allLengths.length >= 3) {
          return _median(allLengths).clamp(2, 10);
        }
      }
      return fallbackPeriodLength;
    }

    return _median(periodLengths).clamp(2, 10);
  }

  static int _median(List<int> values) {
    if (values.isEmpty) return 0;
    final sorted = List<int>.from(values)..sort();
    final middle = sorted.length ~/ 2;
    if (sorted.length % 2 == 1) {
      return sorted[middle];
    } else {
      return ((sorted[middle - 1] + sorted[middle]) / 2).round();
    }
  }
}
