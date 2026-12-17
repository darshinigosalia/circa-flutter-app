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
  final String? emptyPrompt;
  final bool returnRangeOnly;

  const PeriodCalendarBottomSheet({
    super.key,
    this.storage,
    this.initialFocusedDate,
    this.initialRangeStart,
    this.initialRangeEnd,
    this.title,
    this.actionLabel,
    this.emptyPrompt,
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
    String? emptyPrompt,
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
          emptyPrompt: emptyPrompt,
          returnRangeOnly: returnRangeOnly,
        ),
      ),
    );
  }

  @override
  State<PeriodCalendarBottomSheet> createState() => _PeriodCalendarBottomSheetState();
}

class _PeriodEntry {
  final DateTime start;
  final DateTime? end;
  final DateTime? origStart;
  final DateTime? origEnd;
  final bool isActive;
  _PeriodEntry(this.start, this.end, this.origStart, this.origEnd, {this.isActive = false});
  DateTime get effEnd => end ?? start;
  bool contains(DateTime d) => !d.isBefore(start) && !d.isAfter(effEnd);
}

class _PeriodCalendarBottomSheetState extends State<PeriodCalendarBottomSheet> {
  late DateTime _displayMonth;
  DateTime? _rangeStart;
  DateTime? _rangeEnd;
  DateTime? _originalRangeStart;
  DateTime? _originalRangeEnd;
  bool _isSaving = false;
  final List<_PeriodEntry> _staged = [];

  List<_PeriodEntry> _allPeriods() => [
        ..._staged,
        if (_rangeStart != null)
          _PeriodEntry(_rangeStart!, _rangeEnd, _originalRangeStart, _originalRangeEnd, isActive: true),
      ];

  void _commitActive() {
    if (_rangeStart != null) {
      _staged.add(_PeriodEntry(_rangeStart!, _rangeEnd, _originalRangeStart, _originalRangeEnd));
    }
    _rangeStart = null;
    _rangeEnd = null;
    _originalRangeStart = null;
    _originalRangeEnd = null;
  }

  void _activate(_PeriodEntry p) {
    _rangeStart = p.start;
    _rangeEnd = p.end;
    _originalRangeStart = p.origStart;
    _originalRangeEnd = p.origEnd;
  }

  void _removePeriod(_PeriodEntry p) {
    setState(() {
      if (p.isActive) {
        _rangeStart = null;
        _rangeEnd = null;
        _originalRangeStart = null;
        _originalRangeEnd = null;
      } else {
        _staged.remove(p);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    final now = widget.initialFocusedDate ?? widget.initialRangeStart ?? AppClock.now();
    _displayMonth = DateTime(now.year, now.month, 1);

    if (widget.initialRangeStart != null) {
      final s = widget.initialRangeStart!;
      _rangeStart = DateTime(s.year, s.month, s.day);
      if (widget.initialRangeEnd != null) {
        final e = widget.initialRangeEnd!;
        final normEnd = DateTime(e.year, e.month, e.day);
        _rangeEnd = normEnd.isAtSameMomentAs(_rangeStart!) ? null : normEnd;
      }
      _originalRangeStart = _rangeStart;
      _originalRangeEnd = _rangeEnd;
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
    });
  }

  /// Implements Multi-Period Elastic Range Picker Logic.
  void handleDateTap(DateTime rawDate) {
    final date = DateTime(rawDate.year, rawDate.month, rawDate.day);

    if (!widget.returnRangeOnly) {
      // Tapping inside an already-staged period re-activates it for editing.
      final idx = _staged.indexWhere((p) => p.contains(date));
      if (idx != -1) {
        setState(() {
          final p = _staged.removeAt(idx);
          _commitActive();
          _activate(p);
        });
        return;
      }
    }

    // Start a new period (or load a saved one) when nothing is active or the tap is > 10 days away.
    if (!widget.returnRangeOnly) {
      bool far = _rangeStart == null;
      if (!far) {
        final distanceToStart = (date.difference(_rangeStart!).inDays).abs();
        final distanceToEnd = _rangeEnd != null ? (date.difference(_rangeEnd!).inDays).abs() : distanceToStart;
        far = distanceToStart > 10 && distanceToEnd > 10;
      }
      if (far) {
        final existingCycle = widget.storage != null ? _findCycleForDate(date, widget.storage!.getAllLogs()) : null;
        setState(() {
          _commitActive();
          if (existingCycle != null) {
            final start = existingCycle.startDate;
            final end = existingCycle.periodEndDate ?? (existingCycle.periodLength != null ? start.add(Duration(days: existingCycle.periodLength! - 1)) : start);
            _rangeStart = start;
            _rangeEnd = end.isAtSameMomentAs(start) ? null : end;
            _originalRangeStart = _rangeStart;
            _originalRangeEnd = _rangeEnd;
          } else {
            _rangeStart = date;
            _rangeEnd = null;
          }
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
        // Tapping exact rangeStart unselects the range, leaving only end
        setState(() {
          _rangeStart = end;
          _rangeEnd = null;
        });
      } else if (date.isAtSameMomentAs(end)) {
        // Tapping exact rangeEnd unselects the range, leaving only start
        setState(() {
          _rangeEnd = null;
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

  Future<void> _savePeriod(_PeriodEntry period) async {
    final start = period.start;
    final end = period.effEnd;
    final now = AppClock.now();
    // 1. Clean up days that were in the original range but are NOT in the new range
    final Set<DateTime> datesToUnlog = {};
    if (period.origStart != null) {
      final origStart = period.origStart!;
      final origEnd = period.origEnd ?? origStart;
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

  Future<void> _saveSelectedPeriod() async {
    final periods = _allPeriods();
    if (periods.isEmpty) return;
    setState(() => _isSaving = true);

    if (widget.storage != null && !widget.returnRangeOnly) {
      for (final p in periods) {
        await _savePeriod(p);
      }
    }

    final last = periods.last;
    if (mounted) {
      setState(() => _isSaving = false);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(DateTimeRange(start: last.start, end: last.effEnd));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheetBg = widget.returnRangeOnly ? CircaColors.warmCream : CircaColors.bg;
    return Container(
      key: const ValueKey('circa_calendar_bottom_sheet'),
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                Expanded(
                  child: Text(
                    widget.title ?? "Log Period",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: CircaColors.ink,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.returnRangeOnly && _allPeriods().isNotEmpty)
                      TextButton(
                        key: const ValueKey('calendar_sheet_clear_button'),
                        onPressed: () {
                          setState(() {
                            _staged.clear();
                            _rangeStart = null;
                            _rangeEnd = null;
                            _originalRangeStart = null;
                            _originalRangeEnd = null;
                          });
                        },
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: CircaColors.brandSage,
                        ),
                        child: const Text(
                          'Clear',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    IconButton(
                      key: const ValueKey('calendar_sheet_close_button'),
                      icon: const Icon(Icons.close, color: CircaColors.muted),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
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
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),

          // Selected periods (stacked, scrollable)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: _buildSelectionSummary(),
          ),

          // Bottom Action Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: sheetBg,
              border: const Border(top: BorderSide(color: CircaColors.line, width: 1.5)),
            ),
            child: SafeArea(
              top: false,
              child: CircaButton(
                label: _isSaving ? "Saving..." : (widget.actionLabel ?? "Save Period"),
                onPressed: (_allPeriods().isNotEmpty && !_isSaving) ? _saveSelectedPeriod : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionSummary() {
    final periods = _allPeriods();
    if (periods.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: CircaColors.paper,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: CircaColors.line),
        ),
        child: Text(
          widget.emptyPrompt ??
              (widget.returnRangeOnly
                  ? "Tap dates to select start and end dates."
                  : "Tap dates to select your period start and end dates."),
          style: CircaColors.helpText.copyWith(fontSize: 13),
          textAlign: TextAlign.center,
        ),
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 150),
      child: ListView.separated(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        itemCount: periods.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _buildPeriodCard(periods[i]),
      ),
    );
  }

  Widget _buildPeriodCard(_PeriodEntry p) {
    final startStr = DateFormat("MMM d").format(p.start);
    final endStr = DateFormat("MMM d").format(p.effEnd);
    final days = CycleMath.daysBetween(p.start, p.effEnd) + 1;
    final rangeText = p.end == null || p.start.isAtSameMomentAs(p.end!)
        ? "$startStr (1 day)"
        : "$startStr – $endStr ($days days)";

    final rangeAccent =
        widget.returnRangeOnly ? CircaColors.brandSage : CircaColors.accentDeep;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: CircaColors.accentSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: rangeAccent, width: p.isActive ? 1.6 : 1.0),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 18, color: rangeAccent),
            tooltip: widget.returnRangeOnly ? "Clear range" : "Remove period",
            onPressed: () => _removePeriod(p),
          ),
          Expanded(
            child: Text(
              rangeText,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: rangeAccent,
              ),
            ),
          ),
          const SizedBox(width: 12),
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
    final periods = _allPeriods();

    // Full-timeline shading across the displayed month (and 1-day padding for band rounding)
    final showFertility = widget.storage?.isFertilityVisible ?? false;
    final fertileLmp = widget.storage?.mostRecentPeriodStart ?? widget.storage?.profile?.lastPeriod;
    final fertileCycleLength = allLogs.isNotEmpty
        ? CycleExtractor.calculatePredictedCycleLength(
            allLogs,
            fallbackCycleLength: widget.storage?.profile?.cycleLengthInDays ?? 28,
          )
        : (widget.storage?.profile?.cycleLengthInDays ?? 28);
    final fertilePeriodLength = allLogs.isNotEmpty
        ? CycleExtractor.calculatePredictedPeriodLength(
            allLogs,
            fallbackPeriodLength: widget.storage?.profile?.periodLengthInDays ?? 4,
          )
        : (widget.storage?.profile?.periodLengthInDays ?? 4);
    final monthStart = DateTime(_displayMonth.year, _displayMonth.month, 1);
    final monthEnd = DateTime(_displayMonth.year, _displayMonth.month, daysInMonth);
    final timelineShading = CycleMath.buildTimelineShading(
      allLogs: allLogs,
      fallbackLastPeriod: fertileLmp,
      cycleLengthInDays: fertileCycleLength,
      periodLengthInDays: fertilePeriodLength,
      today: today,
      rangeStart: CycleMath.addDays(monthStart, -1),
      rangeEnd: CycleMath.addDays(monthEnd, 1),
      showFertility: showFertility,
    );
    bool isFertileDay(DateTime d) => timelineShading.isFertile(d);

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

            final match = periods.where((p) => p.contains(date));
            final period = match.isEmpty ? null : match.first;
            final isStart = period != null && date.isAtSameMomentAs(period.start);
            final hasEnd = period != null && period.end != null && !period.end!.isAtSameMomentAs(period.start);
            final isEnd = period != null && period.end != null && date.isAtSameMomentAs(period.end!);
            final isInRange = period != null && period.end != null;

            final colIndex = index % 7;

            final hideShadingForSelection = widget.returnRangeOnly ||
                (isInRange || isStart || isEnd);
            final isFertile = !hideShadingForSelection && isFertileDay(date);
            final isPredicted = !hideShadingForSelection &&
                !isRecorded &&
                timelineShading.isPredictedPeriod(date);
            final prevFertile = isFertileDay(CycleMath.addDays(date, -1));
            final nextFertile = isFertileDay(CycleMath.addDays(date, 1));

            return GestureDetector(
              onTap: () => handleDateTap(date),
              behavior: HitTestBehavior.opaque,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Predicted period day soft tint
                  if (isPredicted)
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: CircaColors.clay.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                        border: Border.all(color: CircaColors.clay.withValues(alpha: 0.4), width: 1),
                      ),
                    ),

                  // Predicted fertile window band (sage)
                  if (isFertile && !isPredicted)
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
        if (periods.isEmpty && !widget.returnRangeOnly) ...[
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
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
              ],
            ),
            if (showFertility && fertileLmp != null)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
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
              ),
          ],
        ),
        ],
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

    final bandColor =
        widget.returnRangeOnly ? CircaColors.accentSoft : CircaColors.apricot;

    // Start day: highlight right half
    if (isStart && hasEnd) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          width: 26,
          height: 36,
          decoration: BoxDecoration(
            color: bandColor,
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
          decoration: BoxDecoration(
            color: bandColor,
          ),
        ),
      );
    }

    // Middle day: full width bar, with optional rounded edges at week boundaries
    return Container(
      width: double.infinity,
      height: 36,
      decoration: BoxDecoration(
        color: bandColor,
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

    final activeColor =
        widget.returnRangeOnly ? CircaColors.brandSage : CircaColors.clay;

    if (isStart || isEnd) {
      cellBg = activeColor;
      textColor = Colors.white;
    } else if (isInRange) {
      cellBg = Colors.transparent;
      textColor = activeColor;
    } else if (isRecorded && !widget.returnRangeOnly) {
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
            fontWeight: (isStart || isEnd || isToday || (isRecorded && !widget.returnRangeOnly))
                ? FontWeight.w700
                : FontWeight.w500,
            color: textColor,
          ),
        ),
      ),
    );
  }
}
