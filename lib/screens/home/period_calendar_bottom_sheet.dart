import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../models/day_log.dart';
import '../../services/storage_service.dart';
import '../../utils/cycle_math.dart';
import '../../utils/cycle_extractor.dart';
import '../common/components.dart';
import 'package:circa_app/utils/app_clock.dart';

class PeriodCalendarBottomSheet extends StatefulWidget {
  final StorageService? storage;
  final DateTime? initialFocusedDate;
  final DateTime? initialRangeStart;
  final DateTime? initialRangeEnd;
  final String? title;
  final String? actionLabel;
  final bool returnRangeOnly;

  const PeriodCalendarBottomSheet({
    super.key,
    this.storage,
    this.initialFocusedDate,
    this.initialRangeStart,
    this.initialRangeEnd,
    this.title,
    this.actionLabel,
    this.returnRangeOnly = false,
  });

  /// Static helper to launch the bottom sheet with 80% screen height.
  static Future<dynamic> show(BuildContext context, {
    StorageService? storage,
    DateTime? initialFocusedDate,
    DateTime? initialRangeStart,
    DateTime? initialRangeEnd,
    String? title,
    String? actionLabel,
    bool returnRangeOnly = false,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.8,
        child: PeriodCalendarBottomSheet(
          storage: storage,
          initialFocusedDate: initialFocusedDate,
          initialRangeStart: initialRangeStart,
          initialRangeEnd: initialRangeEnd,
          title: title,
          actionLabel: actionLabel,
          returnRangeOnly: returnRangeOnly,
        ),
      ),
    );
  }

  @override
  State<PeriodCalendarBottomSheet> createState() => _PeriodCalendarBottomSheetState();
}

class _PeriodCalendarBottomSheetState extends State<PeriodCalendarBottomSheet> {
  late DateTime _displayMonth;
  DateTime? _rangeStart;
  DateTime? _rangeEnd;
  DateTime? _originalRangeStart;
  DateTime? _originalRangeEnd;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final now = widget.initialFocusedDate ?? widget.initialRangeStart ?? AppClock.now();
    _displayMonth = DateTime(now.year, now.month, 1);

    if (widget.initialRangeStart != null) {
      _rangeStart = widget.initialRangeStart;
      _rangeEnd = widget.initialRangeEnd;
      _originalRangeStart = _rangeStart;
      _originalRangeEnd = _rangeEnd;
    } else if (widget.storage != null && !widget.returnRangeOnly) {
      _loadActiveRangeForMonth(_displayMonth, targetDate: DateTime(now.year, now.month, now.day));
    }
  }

  void _loadActiveRangeForMonth(DateTime month, {DateTime? targetDate}) {
    if (widget.storage == null || widget.returnRangeOnly) return;
    final allLogs = widget.storage!.getAllLogs();
    if (allLogs.isNotEmpty) {
      final cycle = _getCycleForMonth(month, allLogs) ??
          (targetDate != null ? _findCycleForDate(targetDate, allLogs) : null);

      if (cycle != null) {
        final start = cycle.startDate;
        final end = cycle.periodEndDate ?? (cycle.periodLength != null ? start.add(Duration(days: cycle.periodLength! - 1)) : start);
        _rangeStart = start;
        _rangeEnd = end.isAtSameMomentAs(start) ? null : end;
      } else {
        _rangeStart = null;
        _rangeEnd = null;
      }
    } else {
      _rangeStart = null;
      _rangeEnd = null;
    }
    _originalRangeStart = _rangeStart;
    _originalRangeEnd = _rangeEnd;
  }

  CycleData? _getCycleForMonth(DateTime month, List<DayLog> allLogs) {
    final cycles = CycleExtractor.extractCycles(allLogs);
    for (final cycle in cycles) {
      if (cycle.startDate.year == month.year && cycle.startDate.month == month.month) {
        return cycle;
      }
    }
    return null;
  }

  CycleData? _findCycleForDate(DateTime date, List<DayLog> allLogs) {
    final cycles = CycleExtractor.extractCycles(allLogs);
    final norm = DateTime(date.year, date.month, date.day);
    for (final cycle in cycles) {
      final start = cycle.startDate;
      final end = cycle.periodEndDate ?? (cycle.periodLength != null ? start.add(Duration(days: cycle.periodLength! - 1)) : start);
      if (norm.isAfter(start.subtract(const Duration(days: 3))) && norm.isBefore(end.add(const Duration(days: 3)))) {
        return cycle;
      }
    }
    return null;
  }

  void _changeMonth(int delta) {
    setState(() {
      _displayMonth = DateTime(_displayMonth.year, _displayMonth.month + delta, 1);
      _loadActiveRangeForMonth(_displayMonth);
    });
  }

  /// Implements Multi-Period Elastic Range Picker Logic.
  void handleDateTap(DateTime rawDate) {
    final date = DateTime(rawDate.year, rawDate.month, rawDate.day);

    // If we have an active range in another month or > 10 days away:
    if (_rangeStart != null && !widget.returnRangeOnly) {
      final distanceToStart = (date.difference(_rangeStart!).inDays).abs();
      final distanceToEnd = _rangeEnd != null ? (date.difference(_rangeEnd!).inDays).abs() : distanceToStart;

      // If user tapped far away (> 10 days from start and end), switch to or start a new period
      if (distanceToStart > 10 && distanceToEnd > 10) {
        final existingCycle = widget.storage != null ? _findCycleForDate(date, widget.storage!.getAllLogs()) : null;
        setState(() {
          if (existingCycle != null) {
            final start = existingCycle.startDate;
            final end = existingCycle.periodEndDate ?? (existingCycle.periodLength != null ? start.add(Duration(days: existingCycle.periodLength! - 1)) : start);
            _rangeStart = start;
            _rangeEnd = end.isAtSameMomentAs(start) ? null : end;
          } else {
            _rangeStart = date;
            _rangeEnd = null;
          }
          _originalRangeStart = _rangeStart;
          _originalRangeEnd = _rangeEnd;
        });
        return;
      }
    }

    _applyElasticRangeTap(date);
  }

  void _applyElasticRangeTap(DateTime date) {
    if (_rangeStart == null && _rangeEnd == null) {
      // Scenario A (Initial): Tap Date X -> rangeStart = X, rangeEnd = null
      setState(() {
        _rangeStart = date;
        _rangeEnd = null;
      });
      return;
    }

    if (_rangeStart != null && _rangeEnd == null) {
      final start = _rangeStart!;
      if (date.isAtSameMomentAs(start)) {
        // Scenario E (single day): Tapping exact start deselects it
        setState(() {
          _rangeStart = null;
          _rangeEnd = null;
        });
      } else if (date.isAfter(start)) {
        // Scenario B (Expand Right): Tap Date Y (where Y > X) -> rangeEnd = Y
        setState(() {
          _rangeEnd = date;
        });
      } else {
        // Scenario C (Expand Left): Tap Date W (where W < X) -> rangeStart = W (and rangeEnd becomes the old start)
        setState(() {
          _rangeEnd = start;
          _rangeStart = date;
        });
      }
      return;
    }

    if (_rangeStart != null && _rangeEnd != null) {
      final start = _rangeStart!;
      final end = _rangeEnd!;

      if (date.isAtSameMomentAs(start)) {
        // Scenario E (Shift Start): Tapping exact rangeStart deselects it, shifting start to X+1
        final nextDay = start.add(const Duration(days: 1));
        setState(() {
          if (nextDay.isAfter(end)) {
            _rangeStart = null;
            _rangeEnd = null;
          } else if (nextDay.isAtSameMomentAs(end)) {
            _rangeStart = nextDay;
            _rangeEnd = null;
          } else {
            _rangeStart = nextDay;
          }
        });
      } else if (date.isAtSameMomentAs(end)) {
        // Tapping exact end shifts end back by 1 day
        final prevDay = end.subtract(const Duration(days: 1));
        setState(() {
          if (prevDay.isBefore(start) || prevDay.isAtSameMomentAs(start)) {
            _rangeEnd = null;
          } else {
            _rangeEnd = prevDay;
          }
        });
      } else if (date.isBefore(start)) {
        // Scenario C (Expand Left): Tap Date W (where W < X) -> rangeStart = W
        setState(() {
          _rangeStart = date;
        });
      } else if (date.isAfter(end)) {
        // Scenario B (Expand Right): Tap Date Y (where Y > end) -> rangeEnd = Y
        setState(() {
          _rangeEnd = date;
        });
      } else if (date.isAfter(start) && date.isBefore(end)) {
        // Scenario D (Contract): Tap Y inside [X, Z] -> rangeEnd = Y (deselecting Y+1 to Z)
        setState(() {
          _rangeEnd = date;
        });
      }
    }
  }

  Future<void> _saveSelectedPeriod() async {
    if (_rangeStart == null) return;
    setState(() => _isSaving = true);

    final start = _rangeStart!;
    final end = _rangeEnd ?? _rangeStart!;
    final now = AppClock.now();

    if (widget.storage != null && !widget.returnRangeOnly) {
      // 1. Clean up days that were in the original range but are NOT in the new range
      final Set<DateTime> datesToUnlog = {};
      if (_originalRangeStart != null) {
        final origStart = _originalRangeStart!;
        final origEnd = _originalRangeEnd ?? origStart;
        DateTime d = origStart;
        while (!d.isAfter(origEnd)) {
          if (d.isBefore(start) || d.isAfter(end)) {
            datesToUnlog.add(d);
          }
          d = DateTime(d.year, d.month, d.day + 1);
        }
      }

      for (final unlogDate in datesToUnlog) {
        final existing = widget.storage!.getLogForDate(unlogDate);
        if (existing != null) {
          final hasOtherData = existing.notes.isNotEmpty ||
              existing.symptoms.isNotEmpty ||
              existing.customSymptoms.isNotEmpty ||
              existing.basalBodyTemperature != null ||
              existing.intercourseProtected != null ||
              existing.dischargeAmount != null ||
              existing.dischargeColour != null;

          if (hasOtherData) {
            await widget.storage!.saveLog(existing.copyWith(
              periodStarted: false,
              periodEnded: false,
              bleedingFlowLevel: null,
            ));
          } else {
            await widget.storage!.deleteLog(unlogDate);
          }
        }
      }

      // 2. Iterate through all days in range [start, end] and save
      DateTime cur = start;
      while (!cur.isAfter(end)) {
        final isFirst = cur.isAtSameMomentAs(start);
        final isLast = cur.isAtSameMomentAs(end);
        final existing = widget.storage!.getLogForDate(cur);

        final updatedLog = (existing != null)
            ? existing.copyWith(
                loggedAt: now,
                periodStarted: isFirst,
                periodEnded: isLast,
                bleedingFlowLevel: existing.bleedingFlowLevel ?? 'Medium',
              )
            : DayLog(
                date: cur,
                loggedAt: now,
                periodStarted: isFirst,
                periodEnded: isLast,
                bleedingFlowLevel: 'Medium',
              );

        await widget.storage!.saveLog(updatedLog);
        cur = DateTime(cur.year, cur.month, cur.day + 1);
      }
    }

    if (mounted) {
      setState(() => _isSaving = false);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(DateTimeRange(start: start, end: end));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: CircaColors.bg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag Handle
          const SizedBox(height: 12),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: CircaColors.line,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 12),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.title ?? "Log Period",
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: CircaColors.ink,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: CircaColors.muted),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(color: CircaColors.line, height: 1),

          // Main scrollable calendar content
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                children: [
                  // Month navigation
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left, color: CircaColors.ink),
                        onPressed: () => _changeMonth(-1),
                      ),
                      Text(
                        DateFormat.yMMMM().format(_displayMonth),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: CircaColors.ink,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, color: CircaColors.ink),
                        onPressed: () => _changeMonth(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Calendar Grid
                  _buildCalendarGrid(),
                  const SizedBox(height: 16),

                  // Selection Info / Instructions
                  _buildSelectionSummary(),
                ],
              ),
            ),
          ),

          // Bottom Action Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: const BoxDecoration(
              color: CircaColors.bg,
              border: Border(top: BorderSide(color: CircaColors.line, width: 1.5)),
            ),
            child: SafeArea(
              top: false,
              child: CircaButton(
                label: _isSaving ? "Saving..." : (widget.actionLabel ?? "Save Period"),
                onPressed: (_rangeStart != null && !_isSaving) ? _saveSelectedPeriod : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionSummary() {
    if (_rangeStart == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: CircaColors.paper,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: CircaColors.line),
        ),
        child: Text(
          "Tap dates to select your period start and end dates.",
          style: CircaColors.helpText.copyWith(fontSize: 13),
          textAlign: TextAlign.center,
        ),
      );
    }

    final startStr = DateFormat("MMM d").format(_rangeStart!);
    final end = _rangeEnd ?? _rangeStart!;
    final endStr = DateFormat("MMM d").format(end);
    final days = CycleMath.daysBetween(_rangeStart!, end) + 1;
    final rangeText = _rangeEnd == null || _rangeStart!.isAtSameMomentAs(_rangeEnd!)
        ? "$startStr (1 day)"
        : "$startStr – $endStr ($days days)";

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: CircaColors.accentSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CircaColors.accentDeep, width: 1.2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.check_circle_outline, size: 18, color: CircaColors.accentDeep),
          const SizedBox(width: 8),
          Text(
            "Selected: $rangeText",
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: CircaColors.accentDeep,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarGrid() {
    final daysInMonth = DateTime(_displayMonth.year, _displayMonth.month + 1, 0).day;
    final firstWeekday = DateTime(_displayMonth.year, _displayMonth.month, 1).weekday;
    final startOffset = firstWeekday == 7 ? 0 : firstWeekday;

    final now = AppClock.now();
    final today = DateTime(now.year, now.month, now.day);
    final allLogs = widget.storage?.getAllLogs() ?? [];

    // Predicted fertile window (projected from the most recent period start)
    // Only shown if the user opted in to fertility tracking during onboarding.
    final showFertility = widget.storage?.profile?.showFertility ?? false;
    final fertileLmp = showFertility
        ? (widget.storage?.mostRecentPeriodStart ?? widget.storage?.profile?.lastPeriod)
        : null;
    final fertileCycleLength = widget.storage?.profile?.cycleLengthInDays ?? 28;
    final fertileOvDay = CycleMath.getOvulationDay(fertileCycleLength);
    bool isFertileDay(DateTime d) =>
        fertileLmp != null &&
        !d.isBefore(DateTime(fertileLmp.year, fertileLmp.month, fertileLmp.day)) &&
        CycleMath.isFertileWindow(d, fertileLmp, fertileCycleLength);

    return Column(
      children: [
        // Weekdays Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: ["S", "M", "T", "W", "T", "F", "S"].map((d) {
            return SizedBox(
              width: 36,
              child: Center(
                child: Text(
                  d,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: CircaColors.muted,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),

        // Month Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 0,
            childAspectRatio: 1.15,
          ),
          itemCount: startOffset + daysInMonth,
          itemBuilder: (context, index) {
            if (index < startOffset) return const SizedBox.shrink();

            final day = index - startOffset + 1;
            final date = DateTime(_displayMonth.year, _displayMonth.month, day);
            final isToday = date.isAtSameMomentAs(today);
            final isRecorded = CycleMath.isRecordedPeriodDay(date, allLogs);

            final isStart = _rangeStart != null && date.isAtSameMomentAs(_rangeStart!);
            final hasEnd = _rangeEnd != null && !_rangeEnd!.isAtSameMomentAs(_rangeStart!);
            final isEnd = _rangeEnd != null && date.isAtSameMomentAs(_rangeEnd!);
            final isInRange = _rangeStart != null &&
                _rangeEnd != null &&
                (date.isAfter(_rangeStart!) || date.isAtSameMomentAs(_rangeStart!)) &&
                (date.isBefore(_rangeEnd!) || date.isAtSameMomentAs(_rangeEnd!));

            final colIndex = index % 7;

            final isFertile = !isInRange && !isStart && !isEnd && isFertileDay(date);
            final prevFertile = isFertileDay(date.subtract(const Duration(days: 1)));
            final nextFertile = isFertileDay(date.add(const Duration(days: 1)));

            return GestureDetector(
              onTap: () => handleDateTap(date),
              behavior: HitTestBehavior.opaque,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Predicted fertile window band (sage)
                  if (isFertile)
                    Container(
                      width: double.infinity,
                      height: 36,
                      decoration: BoxDecoration(
                        color: CircaColors.accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.horizontal(
                          left: (!prevFertile || colIndex == 0) ? const Radius.circular(18) : Radius.zero,
                          right: (!nextFertile || colIndex == 6) ? const Radius.circular(18) : Radius.zero,
                        ),
                      ),
                    ),

                  // Connected background for in-range dates
                  if (isInRange)
                    _buildConnectedRangeBackground(
                      isStart: isStart,
                      isEnd: isEnd,
                      hasEnd: hasEnd,
                      colIndex: colIndex,
                    ),

                  // Pill cap or regular circle
                  _buildDayCell(
                    day: day,
                    isStart: isStart,
                    isEnd: isEnd,
                    isInRange: isInRange,
                    isToday: isToday,
                    isRecorded: isRecorded,
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: const BoxDecoration(
                color: CircaColors.clay,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              "Period",
              style: TextStyle(fontSize: 12, color: CircaColors.muted),
            ),
            if (fertileLmp != null) ...[
              const SizedBox(width: 16),
              Container(
                width: 14,
                height: 10,
                decoration: BoxDecoration(
                  color: CircaColors.accent.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                "Fertile window (predicted)",
                style: TextStyle(fontSize: 12, color: CircaColors.muted),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildConnectedRangeBackground({
    required bool isStart,
    required bool isEnd,
    required bool hasEnd,
    required int colIndex,
  }) {
    // If single day, no connected bar
    if (isStart && !hasEnd) return const SizedBox.shrink();

    // Start day: highlight right half
    if (isStart && hasEnd) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          width: 26,
          height: 36,
          decoration: const BoxDecoration(
            color: CircaColors.apricot,
          ),
        ),
      );
    }

    // End day: highlight left half
    if (isEnd) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: 26,
          height: 36,
          decoration: const BoxDecoration(
            color: CircaColors.apricot,
          ),
        ),
      );
    }

    // Middle day: full width bar, with optional rounded edges at week boundaries
    return Container(
      width: double.infinity,
      height: 36,
      decoration: BoxDecoration(
        color: CircaColors.apricot,
        borderRadius: BorderRadius.horizontal(
          left: colIndex == 0 ? const Radius.circular(18) : Radius.zero,
          right: colIndex == 6 ? const Radius.circular(18) : Radius.zero,
        ),
      ),
    );
  }

  Widget _buildDayCell({
    required int day,
    required bool isStart,
    required bool isEnd,
    required bool isInRange,
    required bool isToday,
    required bool isRecorded,
  }) {
    Color? cellBg;
    Color textColor = CircaColors.ink;
    BoxBorder? border;

    if (isStart || isEnd) {
      cellBg = CircaColors.clay;
      textColor = Colors.white;
    } else if (isInRange) {
      cellBg = Colors.transparent;
      textColor = CircaColors.clay;
    } else if (isRecorded) {
      cellBg = CircaColors.clay.withValues(alpha: 0.15);
      textColor = CircaColors.clay;
    }

    if (isToday && !isStart && !isEnd) {
      border = Border.all(color: CircaColors.ink, width: 1.5);
    }

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: cellBg,
        shape: BoxShape.circle,
        border: border,
      ),
      child: Center(
        child: Text(
          "$day",
          style: TextStyle(
            fontSize: 14,
            fontWeight: (isStart || isEnd || isToday || isRecorded) ? FontWeight.w700 : FontWeight.w500,
            color: textColor,
          ),
        ),
      ),
    );
  }
}
