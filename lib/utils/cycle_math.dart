import '../models/day_log.dart';
import 'package:circa_app/utils/app_clock.dart';

class PhaseInfo {
  final String name;
  final String note;

  PhaseInfo(this.name, this.note);
}

class AnchorCycleStatus {
  final int dayInInterval;
  final int daysUntilNext;
  final DateTime nextAnchorDate;

  const AnchorCycleStatus({
    required this.dayInInterval,
    required this.daysUntilNext,
    required this.nextAnchorDate,
  });
}

/// Precomputed date sets for persistent period and fertile window shading
/// across any visible/scrolled date range in `CycleType.periods` mode.
class CycleTimelineShading {
  final Set<DateTime> recordedPeriodDays;
  final Set<DateTime> predictedPeriodDays;
  final Set<DateTime> fertileDays;

  const CycleTimelineShading({
    required this.recordedPeriodDays,
    required this.predictedPeriodDays,
    required this.fertileDays,
  });

  bool isRecordedPeriod(DateTime date) =>
      recordedPeriodDays.contains(CycleMath.normalizeDate(date));

  bool isPredictedPeriod(DateTime date) =>
      predictedPeriodDays.contains(CycleMath.normalizeDate(date));

  bool isFertile(DateTime date) =>
      fertileDays.contains(CycleMath.normalizeDate(date));
}

class CycleMath {
  static const Set<String> _qualifyingFlowLevels = {
    'Light',
    'Medium',
    'Moderate',
    'Heavy',
  };

  /// Normalizes any [DateTime] to a local date-only midnight (YYYY-MM-DD).
  static DateTime normalizeDate(DateTime d) {
    return DateTime(d.year, d.month, d.day);
  }

  static DateTime _utcDate(DateTime d) {
    return DateTime.utc(d.year, d.month, d.day);
  }

  /// Returns exact calendar days between [a] and [b] using UTC date-only
  /// arithmetic so DST transitions never cause off-by-one errors.
  static int daysBetween(DateTime a, DateTime b) {
    return _utcDate(b).difference(_utcDate(a)).inDays;
  }

  /// Adds [days] calendar days to [d] safely across DST transitions,
  /// returning a local date-only midnight [DateTime].
  static DateTime addDays(DateTime d, int days) {
    final utcResult = _utcDate(d).add(Duration(days: days));
    return DateTime(utcResult.year, utcResult.month, utcResult.day);
  }

  /// Returns true if [log] represents a postpartum lochia entry rather than menstrual bleeding.
  static bool isLochiaLog(DayLog log) {
    if (log.bleedingFlowLevel?.toLowerCase() == 'lochia') return true;
    return log.symptoms.keys.any((k) => k.toLowerCase().contains('lochia'));
  }

  /// Returns true if [log] represents a qualifying period bleeding day via explicit
  /// [periodStarted] or logged bleeding flow (`Light`, `Medium`, `Moderate`, `Heavy`),
  /// excluding `Spotting` alone and excluding postpartum `Lochia` logs.
  static bool isPeriodBleedingLog(DayLog log) {
    if (isLochiaLog(log) && !log.periodStarted) return false;
    if (log.periodStarted) return true;
    final level = log.bleedingFlowLevel;
    return level != null && _qualifyingFlowLevels.contains(level);
  }

  /// Groups logged bleeding/period dates into discrete period start dates (Cycle Day 1).
  /// - The first logged qualifying bleeding/period date is a period start.
  /// - Any subsequent qualifying date >= 15 days after the current episode's
  ///   start date begins a new period start; dates < 15 days remain part of
  ///   the ongoing period.
  static List<DateTime> getPeriodStarts(List<DayLog> allLogs) {
    final bleedingDates = allLogs
        .where(isPeriodBleedingLog)
        .map((l) => normalizeDate(l.date))
        .toSet()
        .toList()
      ..sort();

    if (bleedingDates.isEmpty) return [];

    final starts = <DateTime>[bleedingDates.first];
    DateTime currentEpisodeStart = bleedingDates.first;

    for (int i = 1; i < bleedingDates.length; i++) {
      final date = bleedingDates[i];
      if (daysBetween(currentEpisodeStart, date) >= 15) {
        starts.add(date);
        currentEpisodeStart = date;
      }
    }

    return starts;
  }

  /// Returns the most recent detected period start date on or before [focusedDate].
  /// Falls back to [fallbackLastPeriod] only when no bleeding/period logs exist
  /// on or before [focusedDate].
  static DateTime? getActiveCycleStart(
    DateTime focusedDate,
    List<DayLog> allLogs, {
    DateTime? fallbackLastPeriod,
  }) {
    final normFocused = normalizeDate(focusedDate);
    final loggedStarts = getPeriodStarts(allLogs);

    if (loggedStarts.isNotEmpty) {
      final onOrBefore = loggedStarts.where((d) => !d.isAfter(normFocused)).toList();
      if (onOrBefore.isNotEmpty) {
        return onOrBefore.last;
      }
    }

    if (fallbackLastPeriod != null) {
      final normFallback = normalizeDate(fallbackLastPeriod);
      if (!normFallback.isAfter(normFocused)) {
        return normFallback;
      }
    }

    return null;
  }

  /// Returns 1-indexed cycle day from [lmp] to [focusedDate].
  /// Never auto-resets to 1 on a predicted date; continues counting until a new period is logged.
  static int getDayInCycle(DateTime lmp, DateTime focusedDate, int cycleLengthInDays) {
    final elapsed = daysBetween(lmp, focusedDate);
    return elapsed + 1;
  }

  static int _getProjectedDayInCycle(DateTime lmp, DateTime date, int cycleLengthInDays) {
    final elapsed = daysBetween(lmp, date);
    return ((elapsed % cycleLengthInDays) + cycleLengthInDays) % cycleLengthInDays + 1;
  }

  /// Returns the predicted next period start date for the active cycle anchored at [lmp].
  /// Does not auto-advance past [focusedDate] when overdue.
  static DateTime getNextPeriod(DateTime lmp, DateTime focusedDate, int cycleLengthInDays) {
    return addDays(lmp, cycleLengthInDays);
  }

  /// Returns the predicted period date span (`periodLengthInDays` days starting on `nextPeriodStart`).
  static List<DateTime> getPredictedPeriodDates(
    DateTime activePeriodStart,
    int cycleLengthInDays,
    int periodLengthInDays,
  ) {
    final nextStart = addDays(activePeriodStart, cycleLengthInDays);
    final count = periodLengthInDays.clamp(1, 14);
    return List.generate(count, (i) => addDays(nextStart, i));
  }

  /// Formats the countdown from [focusedDate] to [nextPeriodStart]:
  /// - Positive: "in X days" (or "in 1 day")
  /// - Zero: "Expected today"
  /// - Negative: "X days past expected" (or "1 day past expected")
  static String formatPeriodCountdown(DateTime focusedDate, DateTime nextPeriodStart) {
    final diff = daysBetween(focusedDate, nextPeriodStart);
    if (diff > 0) {
      return diff == 1 ? 'in 1 day' : 'in $diff days';
    } else if (diff == 0) {
      return 'Expected today';
    } else {
      final past = -diff;
      return past == 1 ? '1 day past expected' : '$past days past expected';
    }
  }

  /// Computes ovulation day clamped to `(cycleLengthInDays - 14).clamp(8, cycleLengthInDays - 10)`.
  static int getOvulationDay(int cycleLengthInDays) {
    final maxOv = cycleLengthInDays - 10;
    if (maxOv < 8) {
      return maxOv.clamp(1, cycleLengthInDays);
    }
    return (cycleLengthInDays - 14).clamp(8, maxOv);
  }

  /// Assigns the biological cycle phase for [dayInCycle].
  /// - [isRecordedPeriodDay] or (`dayInCycle <= periodLengthInDays` when `!hasShorterPeriodEnded`) -> Menstrual
  /// - `dayInCycle < ovulationDay - 3` -> Follicular
  /// - `ovulationDay - 3 <= dayInCycle <= ovulationDay + 1` -> Ovulation
  /// - `dayInCycle > ovulationDay + 1` -> Luteal
  static PhaseInfo getPhase(
    int dayInCycle,
    int cycleLengthInDays,
    int periodLengthInDays, {
    bool isRecordedPeriodDay = false,
    bool hasShorterPeriodEnded = false,
    bool showFertility = true,
  }) {
    final ovDay = getOvulationDay(cycleLengthInDays);

    if (isRecordedPeriodDay ||
        (!hasShorterPeriodEnded && dayInCycle >= 1 && dayInCycle <= periodLengthInDays)) {
      return PhaseInfo("Menstrual", "Your period; rest and be gentle with yourself.");
    } else if (dayInCycle < ovDay - 3) {
      return PhaseInfo("Follicular", "Energy is building back up.");
    } else if (dayInCycle <= ovDay + 1) {
      return PhaseInfo(
        "Ovulation",
        showFertility
            ? "Your fertile window, most likely to conceive."
            : "Mid-cycle phase.",
      );
    } else if (dayInCycle > cycleLengthInDays) {
      return PhaseInfo("Luteal", "Period expected — log when it starts.");
    } else {
      return PhaseInfo("Luteal", "Winding down toward your next period.");
    }
  }

  /// Returns true if [focusedDate]'s active cycle already has an explicit [periodEnded]
  /// logged on or before [focusedDate] (and before [periodLengthInDays] elapsed).
  static bool hasShorterPeriodEndedForCycle(
    DateTime activeCycleStart,
    DateTime focusedDate,
    List<DayLog> allLogs,
  ) {
    final normStart = normalizeDate(activeCycleStart);
    final normFocused = normalizeDate(focusedDate);
    for (final log in allLogs) {
      if (!log.periodEnded) continue;
      final d = normalizeDate(log.date);
      if (!d.isBefore(normStart) && !d.isAfter(normFocused)) {
        // Ensure it belongs to this cycle (within 14 days of start)
        if (daysBetween(normStart, d) < 15) {
          return true;
        }
      }
    }
    return false;
  }

  /// Fertile window: 5-day span from `ovulationDay - 3` through `ovulationDay + 1` inclusive.
  static bool isFertileWindow(DateTime date, DateTime lmp, int cycleLengthInDays) {
    final normDate = normalizeDate(date);
    final normLmp = normalizeDate(lmp);
    if (normDate.isBefore(normLmp)) return false;

    final dayInCycle = _getProjectedDayInCycle(normLmp, normDate, cycleLengthInDays);
    final ovDay = getOvulationDay(cycleLengthInDays);
    return dayInCycle >= (ovDay - 3) && dayInCycle <= (ovDay + 1);
  }

  static bool isOvulationDay(DateTime date, DateTime lmp, int cycleLengthInDays) {
    final normDate = normalizeDate(date);
    final normLmp = normalizeDate(lmp);
    if (normDate.isBefore(normLmp)) return false;

    final dayInCycle = _getProjectedDayInCycle(normLmp, normDate, cycleLengthInDays);
    return dayInCycle == getOvulationDay(cycleLengthInDays);
  }

  static bool isPredictedPeriod(
    DateTime date,
    DateTime lmp,
    int cycleLengthInDays,
    int periodLengthInDays,
  ) {
    final today = normalizeDate(AppClock.now());
    final normDate = normalizeDate(date);

    // Predictions are strictly for the future
    if (!normDate.isAfter(today)) {
      return false;
    }

    final normLmp = normalizeDate(lmp);
    final daysSinceLmp = daysBetween(normLmp, normDate);
    if (daysSinceLmp < cycleLengthInDays) {
      return false;
    }

    final dayInCycle = (daysSinceLmp % cycleLengthInDays) + 1;
    return dayInCycle <= periodLengthInDays;
  }

  /// Returns true if [date] is a recorded period day (via explicit period range
  /// `periodStarted`..`periodEnded` or qualifying bleeding flow `Light`/`Medium`/`Moderate`/`Heavy`,
  /// excluding `Spotting` alone and excluding postpartum `Lochia` logs).
  static bool isRecordedPeriodDay(DateTime date, List<DayLog> allLogs) {
    final normDate = normalizeDate(date);

    // First, check direct manual logs for this day
    final exactLog = allLogs.where((l) {
      return normalizeDate(l.date).isAtSameMomentAs(normDate);
    }).firstOrNull;

    if (exactLog != null) {
      if (isLochiaLog(exactLog) && !exactLog.periodStarted && !exactLog.periodEnded) {
        return false;
      }
      if (isPeriodBleedingLog(exactLog) || exactLog.periodEnded) {
        return true;
      }
    }

    // Second, check if it falls within any closed span [periodStarted -> periodEnded]
    final sortedStarts = allLogs
        .where((l) => l.periodStarted)
        .map((l) => normalizeDate(l.date))
        .toSet()
        .toList()
      ..sort();

    final sortedEnds = allLogs
        .where((l) => l.periodEnded)
        .map((l) => normalizeDate(l.date))
        .toSet()
        .toList()
      ..sort();

    for (int i = 0; i < sortedStarts.length; i++) {
      final start = sortedStarts[i];
      final nextStart = (i + 1 < sortedStarts.length) ? sortedStarts[i + 1] : null;

      // Find the first periodEnded on or after this start (and before nextStart if any)
      final end = sortedEnds.where((e) {
        if (e.isBefore(start)) return false;
        if (nextStart != null && !e.isBefore(nextStart)) return false;
        return true;
      }).firstOrNull;

      if (end != null) {
        if (!normDate.isBefore(start) && !normDate.isAfter(end)) {
          return true;
        }
      }
    }

    return false;
  }

  /// Calculates day count and next anchor date for `CycleType.noPeriods` recurring anchors.
  static AnchorCycleStatus getAnchorStatus(
    DateTime anchorDate,
    int intervalDays,
    DateTime focusedDate,
  ) {
    final safeInterval = intervalDays > 0 ? intervalDays : 1;
    final sinceDays = daysBetween(anchorDate, focusedDate);
    final offset = ((sinceDays % safeInterval) + safeInterval) % safeInterval;
    final dayInInterval = offset + 1;
    final daysUntilNext = safeInterval - offset;
    final nextAnchorDate = addDays(focusedDate, daysUntilNext);
    return AnchorCycleStatus(
      dayInInterval: dayInInterval,
      daysUntilNext: daysUntilNext,
      nextAnchorDate: nextAnchorDate,
    );
  }

  /// Builds persistent period (recorded + predicted) and fertile window date sets
  /// across `[rangeStart, rangeEnd]` for all recorded cycles and future projections.
  /// Independent of `_focusedDate` so scrolling or tapping never alters other dates' shading.
  static CycleTimelineShading buildTimelineShading({
    required List<DayLog> allLogs,
    required DateTime? fallbackLastPeriod,
    required int cycleLengthInDays,
    required int periodLengthInDays,
    required DateTime today,
    required DateTime rangeStart,
    required DateTime rangeEnd,
    required bool showFertility,
  }) {
    final normToday = normalizeDate(today);
    final normRangeStart = normalizeDate(rangeStart);
    final normRangeEnd = normalizeDate(rangeEnd);
    final safeCycleLen = cycleLengthInDays > 0 ? cycleLengthInDays : 28;
    final safePeriodLen = periodLengthInDays.clamp(1, 14);

    final recordedPeriodDays = <DateTime>{};
    final predictedPeriodDays = <DateTime>{};
    final fertileDays = <DateTime>{};

    // 1. Collect all recorded period days (qualifying bleeding + explicit periodEnded + closed spans)
    for (final log in allLogs) {
      if (isLochiaLog(log) && !log.periodStarted && !log.periodEnded) continue;
      if (isPeriodBleedingLog(log) || log.periodEnded) {
        final d = normalizeDate(log.date);
        if (!d.isBefore(normRangeStart) && !d.isAfter(normRangeEnd)) {
          recordedPeriodDays.add(d);
        }
      }
    }

    final sortedStarts = allLogs
        .where((l) => l.periodStarted)
        .map((l) => normalizeDate(l.date))
        .toSet()
        .toList()
      ..sort();
    final sortedEnds = allLogs
        .where((l) => l.periodEnded)
        .map((l) => normalizeDate(l.date))
        .toSet()
        .toList()
      ..sort();

    for (int i = 0; i < sortedStarts.length; i++) {
      final start = sortedStarts[i];
      final nextStart = (i + 1 < sortedStarts.length) ? sortedStarts[i + 1] : null;
      final end = sortedEnds.where((e) {
        if (e.isBefore(start)) return false;
        if (nextStart != null && !e.isBefore(nextStart)) return false;
        return true;
      }).firstOrNull;

      if (end != null) {
        DateTime cur = start;
        while (!cur.isAfter(end)) {
          if (!cur.isBefore(normRangeStart) && !cur.isAfter(normRangeEnd)) {
            recordedPeriodDays.add(cur);
          }
          cur = addDays(cur, 1);
        }
      }
    }

    // 2. Determine all cycle starts across the timeline
    var cycleStarts = getPeriodStarts(allLogs);
    if (cycleStarts.isEmpty && fallbackLastPeriod != null) {
      cycleStarts = [normalizeDate(fallbackLastPeriod)];
    }
    if (cycleStarts.isEmpty) {
      return CycleTimelineShading(
        recordedPeriodDays: recordedPeriodDays,
        predictedPeriodDays: predictedPeriodDays,
        fertileDays: fertileDays,
      );
    }

    final ovOffset = getOvulationDay(safeCycleLen) - 1;

    void addFertileWindow(DateTime cycleStart, DateTime? upperExclusiveBound) {
      if (!showFertility) return;
      final fStart = addDays(cycleStart, ovOffset - 3);
      final fEnd = addDays(cycleStart, ovOffset + 1);
      DateTime cur = fStart;
      while (!cur.isAfter(fEnd)) {
        if (upperExclusiveBound != null && !cur.isBefore(upperExclusiveBound)) break;
        if (!cur.isBefore(normRangeStart) && !cur.isAfter(normRangeEnd)) {
          fertileDays.add(cur);
        }
        cur = addDays(cur, 1);
      }
    }

    // Fertile windows for all recorded cycles (past + active)
    for (int i = 0; i < cycleStarts.length; i++) {
      final start = cycleStarts[i];
      final nextStart = (i + 1 < cycleStarts.length) ? cycleStarts[i + 1] : null;
      addFertileWindow(start, nextStart);
    }

    // Future projected cycles from the latest cycle start
    final latestStart = cycleStarts.last;
    int k = 1;
    while (true) {
      final projStart = addDays(latestStart, k * safeCycleLen);
      if (projStart.isAfter(normRangeEnd)) break;

      for (int p = 0; p < safePeriodLen; p++) {
        final pd = addDays(projStart, p);
        if (pd.isAfter(normToday) &&
            !recordedPeriodDays.contains(pd) &&
            !pd.isBefore(normRangeStart) &&
            !pd.isAfter(normRangeEnd)) {
          predictedPeriodDays.add(pd);
        }
      }

      addFertileWindow(projStart, null);
      k++;
    }

    return CycleTimelineShading(
      recordedPeriodDays: recordedPeriodDays,
      predictedPeriodDays: predictedPeriodDays,
      fertileDays: fertileDays,
    );
  }
}
