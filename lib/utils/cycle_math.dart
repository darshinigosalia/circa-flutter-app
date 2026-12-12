import '../models/day_log.dart';
import 'package:circa_app/utils/app_clock.dart';

class PhaseInfo {
  final String name;
  final String note;

  PhaseInfo(this.name, this.note);
}

class CycleMath {

  static int daysBetween(DateTime a, DateTime b) {
    final aNormalized = DateTime(a.year, a.month, a.day);
    final bNormalized = DateTime(b.year, b.month, b.day);
    return bNormalized.difference(aNormalized).inDays;
  }

  /// Returns true if [log] represents a period day via explicit [periodStarted]
  /// or logged bleeding flow (`Light`, `Medium`, or `Heavy`).
  static bool isPeriodBleedingLog(DayLog log) {
    if (log.periodStarted) return true;
    final level = log.bleedingFlowLevel;
    return level == 'Light' || level == 'Medium' || level == 'Heavy';
  }

  /// Groups logged bleeding/period dates into discrete period start dates (Cycle Day 1).
  /// - The first logged bleeding/period date is a period start.
  /// - Any subsequent logged bleeding/period date >= 15 days after the current
  ///   episode's start date begins a new period start; dates within 14 days
  ///   remain part of the ongoing period.
  static List<DateTime> getPeriodStarts(List<DayLog> allLogs) {
    final bleedingDates = allLogs
        .where(isPeriodBleedingLog)
        .map((l) => DateTime(l.date.year, l.date.month, l.date.day))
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
    final normFocused = DateTime(focusedDate.year, focusedDate.month, focusedDate.day);
    final loggedStarts = getPeriodStarts(allLogs);

    if (loggedStarts.isNotEmpty) {
      final onOrBefore = loggedStarts.where((d) => !d.isAfter(normFocused)).toList();
      if (onOrBefore.isNotEmpty) {
        return onOrBefore.last;
      }
    }

    if (fallbackLastPeriod != null) {
      final normFallback = DateTime(
        fallbackLastPeriod.year,
        fallbackLastPeriod.month,
        fallbackLastPeriod.day,
      );
      if (!normFallback.isAfter(normFocused)) {
        return normFallback;
      }
    }

    return null;
  }

  static int getDayInCycle(DateTime lmp, DateTime today, int cycleLengthInDays) {
    final elapsed = daysBetween(lmp, today);
    return elapsed + 1;
  }

  static int _getProjectedDayInCycle(DateTime lmp, DateTime date, int cycleLengthInDays) {
    final elapsed = daysBetween(lmp, date);
    return ((elapsed % cycleLengthInDays) + cycleLengthInDays) % cycleLengthInDays + 1;
  }

  static DateTime getNextPeriod(DateTime lmp, DateTime today, int cycleLengthInDays) {
    final lmpNorm = DateTime(lmp.year, lmp.month, lmp.day);
    final todayNorm = DateTime(today.year, today.month, today.day);

    DateTime next = lmpNorm.add(Duration(days: cycleLengthInDays));
    while (!next.isAfter(todayNorm)) {
      next = next.add(Duration(days: cycleLengthInDays));
    }
    return next;
  }

  static int getOvulationDay(int cycleLengthInDays) {
    return cycleLengthInDays - 14;
  }

  static PhaseInfo getPhase(
    int dayInCycle,
    int cycleLengthInDays,
    int periodLengthInDays, {
    bool isRecordedPeriodDay = false,
  }) {
    final ovDay = getOvulationDay(cycleLengthInDays);

    if (isRecordedPeriodDay) {
      return PhaseInfo("Menstrual", "Your period; rest and be gentle with yourself.");
    } else if (dayInCycle < ovDay - 2) {
      return PhaseInfo("Follicular", "Energy is building back up.");
    } else if (dayInCycle <= ovDay + 1) {
      return PhaseInfo("Ovulation", "Your fertile window, most likely to conceive.");
    } else if (dayInCycle > cycleLengthInDays) {
      return PhaseInfo("Luteal", "Period expected — log when it starts.");
    } else {
      return PhaseInfo("Luteal", "Winding down toward your next period.");
    }
  }

  static bool isFertileWindow(DateTime date, DateTime lmp, int cycleLengthInDays) {
    final dayInCycle = _getProjectedDayInCycle(lmp, date, cycleLengthInDays);
    final ovDay = getOvulationDay(cycleLengthInDays);
    return dayInCycle >= (ovDay - 3) && dayInCycle <= (ovDay + 1);
  }

  static bool isOvulationDay(DateTime date, DateTime lmp, int cycleLengthInDays) {
    final dayInCycle = _getProjectedDayInCycle(lmp, date, cycleLengthInDays);
    return dayInCycle == getOvulationDay(cycleLengthInDays);
  }

  static bool isPredictedPeriod(DateTime date, DateTime lmp, int cycleLengthInDays, int periodLengthInDays) {
    final today = DateTime(AppClock.now().year, AppClock.now().month, AppClock.now().day);
    final normDate = DateTime(date.year, date.month, date.day);
    
    // Predictions are strictly for the future
    if (normDate.isBefore(today) || normDate.isAtSameMomentAs(today)) {
      return false;
    }

    final lmpNorm = DateTime(lmp.year, lmp.month, lmp.day);
    final daysSinceLmp = daysBetween(lmpNorm, normDate);
    if (daysSinceLmp < cycleLengthInDays) {
      return false;
    }

    final dayInCycle = (daysSinceLmp % cycleLengthInDays) + 1;
    return dayInCycle <= periodLengthInDays;
  }

  static bool isRecordedPeriodDay(DateTime date, List<DayLog> allLogs) {
    final normDate = DateTime(date.year, date.month, date.day);
    
    // First, check direct manual logs for this day
    final exactLog = allLogs.where((l) {
      final ld = DateTime(l.date.year, l.date.month, l.date.day);
      return ld.isAtSameMomentAs(normDate);
    }).firstOrNull;

    if (exactLog != null) {
      if (exactLog.bleedingFlowLevel != null || exactLog.periodStarted || exactLog.periodEnded) {
        return true;
      }
    }

    // Second, check if it falls within any closed span [periodStarted -> periodEnded]
    final sortedStarts = allLogs
        .where((l) => l.periodStarted)
        .map((l) => DateTime(l.date.year, l.date.month, l.date.day))
        .toSet()
        .toList()
      ..sort();

    final sortedEnds = allLogs
        .where((l) => l.periodEnded)
        .map((l) => DateTime(l.date.year, l.date.month, l.date.day))
        .toSet()
        .toList()
      ..sort();

    for (int i = 0; i < sortedStarts.length; i++) {
      final start = sortedStarts[i];
      final nextStart = (i + 1 < sortedStarts.length) ? sortedStarts[i + 1] : null;

      // Find the first periodEnded on or after this start (and before nextStart if any)
      final end = sortedEnds.where((e) {
        if (e.isBefore(start)) return false;
        if (nextStart != null && (e.isAfter(nextStart) || e.isAtSameMomentAs(nextStart))) return false;
        return true;
      }).firstOrNull;

      if (end != null) {
        // Closed span from start to end inclusive
        if ((normDate.isAtSameMomentAs(start) || normDate.isAfter(start)) &&
            (normDate.isAtSameMomentAs(end) || normDate.isBefore(end))) {
          return true;
        }
      }
    }

    return false;
  }
}
