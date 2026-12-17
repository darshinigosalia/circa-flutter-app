import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/day_log.dart';
import '../../services/storage_service.dart';
import '../../theme/colors.dart';
import '../../utils/app_clock.dart';
import '../../utils/cycle_extractor.dart';
import '../../utils/cycle_math.dart';
import '../../utils/pregnancy_math.dart';
import '../home/period_calendar_bottom_sheet.dart';
import 'chart_tracker_models.dart';
import 'tracker_sparkline_card.dart';
import 'tracker_symbol_painter.dart';

enum ChartTimeRange {
  currentCycle,
  monthly,
  customRange,
}

class ChartsTrackedLogsTab extends StatefulWidget {
  final StorageService storage;
  final ChartMode? modeOverride;
  final MenopausePlaceholderConfig? menopausePlaceholder;

  const ChartsTrackedLogsTab({
    super.key,
    required this.storage,
    this.modeOverride,
    this.menopausePlaceholder,
  });

  @override
  State<ChartsTrackedLogsTab> createState() => _ChartsTrackedLogsTabState();
}

class _ChartsTrackedLogsTabState extends State<ChartsTrackedLogsTab> {
  static const double _portraitYAxisWidth = 124.0;
  static const double _landscapeYAxisWidth = 176.0;
  static const double _portraitDayColWidth = 54.0;
  static const double _landscapeDayColWidth = 58.0;
  static const double _rowHeight = 38.0;
  static const double _xAxisHeaderHeight = 48.0;

  late ChartTimeRange _timeRange;
  late DateTime _selectedMonth;
  DateTimeRange? _customRange;
  bool _showFilterDrawer = false;
  bool _showActiveOnly = false;
  Set<String> _enabledTrackerIds = {};
  SelectedCellInspection? _selectedCell;
  TrackerDefinition? _selectedSparklineTracker;

  final ScrollController _headerHorizontalCtrl = ScrollController();
  final ScrollController _gridHorizontalCtrl = ScrollController();
  bool _syncingScroll = false;

  ChartMode get _mode =>
      resolveChartMode(widget.storage.profile, override: widget.modeOverride);

  @override
  void initState() {
    super.initState();
    final now = AppClock.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _timeRange = _mode == ChartMode.cycle
        ? ChartTimeRange.currentCycle
        : ChartTimeRange.monthly;

    _initTrackerSelection();
    widget.storage.addListener(_onStorageChanged);

    _headerHorizontalCtrl.addListener(() {
      if (_syncingScroll) return;
      _syncingScroll = true;
      if (_gridHorizontalCtrl.hasClients &&
          _gridHorizontalCtrl.offset != _headerHorizontalCtrl.offset) {
        _gridHorizontalCtrl.jumpTo(_headerHorizontalCtrl.offset);
      }
      _syncingScroll = false;
    });

    _gridHorizontalCtrl.addListener(() {
      if (_syncingScroll) return;
      _syncingScroll = true;
      if (_headerHorizontalCtrl.hasClients &&
          _headerHorizontalCtrl.offset != _gridHorizontalCtrl.offset) {
        _headerHorizontalCtrl.jumpTo(_gridHorizontalCtrl.offset);
      }
      _syncingScroll = false;
    });
  }

  @override
  void didUpdateWidget(covariant ChartsTrackedLogsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modeOverride != widget.modeOverride) {
      _selectedCell = null;
      _selectedSparklineTracker = null;
      _timeRange = _mode == ChartMode.cycle
          ? ChartTimeRange.currentCycle
          : ChartTimeRange.monthly;
      _initTrackerSelection();
    widget.storage.addListener(_onStorageChanged);
    }
  }

  @override
  void dispose() {
    widget.storage.removeListener(_onStorageChanged);
    _headerHorizontalCtrl.dispose();
    _gridHorizontalCtrl.dispose();
    super.dispose();
  }

  void _onStorageChanged() {
    if (!mounted) return;
    final available = ChartTrackerRegistry.trackersForMode(
      _mode,
      profile: widget.storage.profile,
    );
    final availableIds = available.map((t) => t.id).toSet();
    final hormoneIds = available
        .where((t) => ChartTrackerRegistry.isHormoneTrackerId(t.id))
        .map((t) => t.id);

    setState(() {
      _enabledTrackerIds.removeWhere((id) => !availableIds.contains(id));
      _enabledTrackerIds.addAll(hormoneIds);
      if (_selectedSparklineTracker != null &&
          !availableIds.contains(_selectedSparklineTracker!.id)) {
        _selectedSparklineTracker = null;
      }
      if (_selectedCell != null &&
          !availableIds.contains(_selectedCell!.tracker.id)) {
        _selectedCell = null;
      }
    });
  }

  void _initTrackerSelection() {
    final available = ChartTrackerRegistry.trackersForMode(
      _mode,
      profile: widget.storage.profile,
    );
    final allLogs = widget.storage.getAllLogs();

    // Default to trackers that have logged data; if none logged yet, show all mode trackers.
    final activeIds = <String>{};
    for (final tracker in available) {
      final hasAny = allLogs.any((log) => tracker.extractDetail(log) != null);
      if (hasAny) {
        activeIds.add(tracker.id);
      }
    }

    if (activeIds.isEmpty) {
      _enabledTrackerIds = available.map((t) => t.id).toSet();
    } else {
      for (final tracker in available) {
        if (ChartTrackerRegistry.isHormoneTrackerId(tracker.id)) {
          activeIds.add(tracker.id);
        }
      }
      _enabledTrackerIds = activeIds;
    }
  }

  DateTime _normalizeDate(DateTime d) => DateTime(d.year, d.month, d.day);

  Map<DateTime, DayLog> _indexLogs(List<DayLog> logs) {
    final map = <DateTime, DayLog>{};
    for (final log in logs) {
      map[_normalizeDate(log.date)] = log;
    }
    return map;
  }

  List<ChartDayEntry> _buildDayEntries(List<DayLog> allLogs) {
    final now = _normalizeDate(AppClock.now());
    final profile = widget.storage.profile;
    final logsByDate = _indexLogs(allLogs);
    final dateFmt = DateFormat('MMM d');

    DateTime startDate;
    DateTime endDate;
    DateTime? cycleStart;

    if (_mode == ChartMode.cycle && _timeRange == ChartTimeRange.currentCycle) {
      final cycles = CycleExtractor.extractCycles(allLogs);
      if (cycles.isNotEmpty) {
        cycleStart = _normalizeDate(cycles.first.startDate);
        startDate = cycleStart;
        final cycleLen = cycles.first.length ??
            (profile?.cycleLengthInDays ?? 28).clamp(14, 45);
        final plannedEnd = cycleStart.add(Duration(days: cycleLen - 1));
        endDate = plannedEnd.isAfter(now) ? now : plannedEnd;
        if (endDate.isBefore(startDate)) endDate = startDate;
      } else {
        endDate = now;
        startDate = now.subtract(const Duration(days: 27));
      }
    } else if (_timeRange == ChartTimeRange.monthly) {
      startDate = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
      final monthEnd =
          DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0);
      endDate = monthEnd.isAfter(now) ? now : monthEnd;
      if (endDate.isBefore(startDate)) {
        endDate = startDate;
      }
    } else if (_timeRange == ChartTimeRange.customRange &&
        _customRange != null) {
      startDate = _normalizeDate(_customRange!.start);
      endDate = _normalizeDate(_customRange!.end);
    } else {
      endDate = now;
      startDate = now.subtract(const Duration(days: 29));
    }

    final days = <ChartDayEntry>[];
    final totalDays = CycleMath.daysBetween(startDate, endDate) + 1;
    final lmp = profile?.lastPeriod != null
        ? CycleMath.normalizeDate(profile!.lastPeriod!)
        : null;

    for (int i = 0; i < totalDays; i++) {
      final date = CycleMath.addDays(startDate, i);
      final log = logsByDate[date];
      final dateLabel = dateFmt.format(date);

      String primary;
      String secondary;
      String fullLabel;

      if (_mode == ChartMode.pregnancy && lmp != null && !date.isBefore(lmp)) {
        final elapsed = PregnancyMath.getElapsedDays(lmp, date);
        final w = PregnancyMath.getWeeks(elapsed);
        final d = PregnancyMath.getDays(elapsed);
        primary = 'W$w·D$d';
        secondary = dateLabel;
        fullLabel = 'Week $w, Day $d · $dateLabel';
      } else if (_mode == ChartMode.cycle && cycleStart != null) {
        final cycleDay = CycleMath.daysBetween(cycleStart, date) + 1;
        primary = 'D$cycleDay';
        secondary = dateLabel;
        fullLabel = 'Cycle Day $cycleDay · $dateLabel';
      } else {
        primary = DateFormat('d').format(date);
        secondary = DateFormat('MMM').format(date);
        fullLabel = DateFormat('EEE, MMM d').format(date);
      }

      days.add(ChartDayEntry(
        date: date,
        primaryLabel: primary,
        secondaryLabel: secondary,
        fullDayLabel: fullLabel,
        log: log,
      ));
    }

    return days;
  }

  Future<void> _pickDateRange() async {
    final now = _normalizeDate(AppClock.now());
    final picked = await PeriodCalendarBottomSheet.show(
      context,
      storage: widget.storage,
      initialFocusedDate: _customRange?.end ?? now,
      initialRangeStart: _customRange?.start,
      initialRangeEnd: _customRange?.end,
      title: 'Select date range',
      actionLabel: 'Apply range',
      emptyPrompt: 'Tap dates to select start and end dates.',
      returnRangeOnly: true,
    );
    if (picked is DateTimeRange && mounted) {
      setState(() {
        _customRange = picked;
        _timeRange = ChartTimeRange.customRange;
        _selectedCell = null;
        _selectedSparklineTracker = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == ChartMode.menopause) {
      return _buildMenopausePlaceholder();
    }

    final allLogs = widget.storage.getAllLogs();
    final days = _buildDayEntries(allLogs);
    final modeTrackers = ChartTrackerRegistry.trackersForMode(
      _mode,
      profile: widget.storage.profile,
    );

    final visibleTrackers = modeTrackers.where((t) {
      if (!_enabledTrackerIds.contains(t.id)) return false;
      if (_showActiveOnly) {
        return days.any((d) => d.log != null && t.extractDetail(d.log!) != null);
      }
      return true;
    }).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPortrait = constraints.maxHeight > constraints.maxWidth;
        final yAxisWidth =
            isPortrait ? _portraitYAxisWidth : _landscapeYAxisWidth;
        final availableGridWidth =
            math.max(0.0, constraints.maxWidth - yAxisWidth);
        final double dayColWidth;
        if (isPortrait) {
          dayColWidth = _portraitDayColWidth;
        } else if (days.isNotEmpty) {
          dayColWidth = math.max(
            _landscapeDayColWidth,
            (availableGridWidth / days.length)
                .clamp(_landscapeDayColWidth, 84.0),
          );
        } else {
          dayColWidth = _landscapeDayColWidth;
        }

        return Container(
          color: CircaColors.warmCream,
          child: Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  if (_selectedCell != null ||
                      _selectedSparklineTracker != null) {
                    setState(() {
                      _selectedCell = null;
                      _selectedSparklineTracker = null;
                    });
                  }
                },
                child: Column(
                  children: [
                    _buildTopControlBar(
                      modeTrackers,
                      visibleTrackers,
                      isPortrait: isPortrait,
                    ),
                    _buildSymbolLegendBar(
                      visibleTrackers,
                      isPortrait: isPortrait,
                    ),
                    if (_showFilterDrawer)
                      _buildFilterPanel(
                        modeTrackers,
                        days,
                        isPortrait: isPortrait,
                      ),
                    Expanded(
                      child: visibleTrackers.isEmpty
                          ? _buildEmptyFilterState()
                          : _buildMatrixChart(
                              days,
                              visibleTrackers,
                              isPortrait: isPortrait,
                              yAxisWidth: yAxisWidth,
                              dayColWidth: dayColWidth,
                            ),
                    ),
                  ],
                ),
              ),
              if (_selectedCell != null)
                _buildInspectionCallout(
                  _selectedCell!,
                  maxWidth: isPortrait
                      ? math.max(220.0, constraints.maxWidth - 32)
                      : 320.0,
                ),
              if (_selectedSparklineTracker != null)
                Positioned(
                  left: isPortrait ? 16 : null,
                  right: 16,
                  bottom: 12,
                  child: TrackerSparklineCard(
                    series: _buildSparklineSeries(
                      _selectedSparklineTracker!,
                      days,
                      allLogs,
                    ),
                    maxWidth: isPortrait
                        ? math.max(240.0, constraints.maxWidth - 32)
                        : 380.0,
                    onClose: () =>
                        setState(() => _selectedSparklineTracker = null),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopControlBar(
    List<TrackerDefinition> modeTrackers,
    List<TrackerDefinition> visibleTrackers, {
    required bool isPortrait,
  }) {
    final options = <(ChartTimeRange, String)>[
      if (_mode == ChartMode.cycle) (ChartTimeRange.currentCycle, 'Cycle'),
      (ChartTimeRange.monthly, 'Month'),
      (ChartTimeRange.customRange, 'Range'),
    ];

    final segmentedControl = Container(
      key: const ValueKey('charts_time_segmented_control'),
      width: double.infinity,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: CircaColors.line),
      ),
      child: Row(
        children: options.map((opt) {
          final range = opt.$1;
          final label = opt.$2;
          final isSelected = _timeRange == range;
          return Expanded(
            child: GestureDetector(
              key: ValueKey('time_segment_${range.name}'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (range == ChartTimeRange.customRange) {
                  _pickDateRange();
                } else {
                  setState(() {
                    _timeRange = range;
                    _selectedCell = null;
                    _selectedSparklineTracker = null;
                  });
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: EdgeInsets.symmetric(
                  vertical: isPortrait ? 7 : 6,
                  horizontal: 8,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? CircaColors.brandSage
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(19),
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isPortrait ? 12 : 12.5,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : CircaColors.ink,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );

    final filterChip = FilterChip(
      label: Text(
        'Tracked logs (${visibleTrackers.length}/${modeTrackers.length})',
        style: TextStyle(
          fontSize: isPortrait ? 11.5 : 12,
          fontWeight: FontWeight.w600,
          color: _showFilterDrawer ? Colors.white : CircaColors.brandSage,
        ),
      ),
      avatar: Icon(
        Icons.tune,
        size: 15,
        color: _showFilterDrawer ? Colors.white : CircaColors.brandSage,
      ),
      selected: _showFilterDrawer,
      showCheckmark: false,
      onSelected: (val) => setState(() => _showFilterDrawer = val),
      selectedColor: CircaColors.brandSage,
      backgroundColor: CircaColors.paper,
      side: const BorderSide(color: CircaColors.line),
      visualDensity: VisualDensity.compact,
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isPortrait ? 12 : 16,
        vertical: 8,
      ),
      decoration: const BoxDecoration(
        color: CircaColors.warmCream,
        border: Border(bottom: BorderSide(color: CircaColors.line, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          segmentedControl,
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_timeRange == ChartTimeRange.monthly) _buildMonthStepper(),
              if (_timeRange == ChartTimeRange.customRange &&
                  _customRange != null)
                _buildRangeSummaryChip(),
              filterChip,
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRangeSummaryChip() {
    final range = _customRange!;
    final fmt = DateFormat('MMM d');
    final label = range.start.isAtSameMomentAs(range.end)
        ? fmt.format(range.start)
        : '${fmt.format(range.start)} – ${fmt.format(range.end)}';
    return InkWell(
      key: const ValueKey('charts_active_range_chip'),
      onTap: _pickDateRange,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: CircaColors.paper,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: CircaColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.date_range_outlined,
              size: 14,
              color: CircaColors.brandSage,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: CircaColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthStepper() {
    final now = AppClock.now();
    final canGoNext = _selectedMonth.year < now.year ||
        (_selectedMonth.year == now.year && _selectedMonth.month < now.month);
    return Container(
      decoration: BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CircaColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => setState(() {
              _selectedMonth =
                  DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
              _selectedCell = null;
              _selectedSparklineTracker = null;
            }),
            borderRadius: BorderRadius.circular(16),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Icon(Icons.chevron_left, size: 16, color: CircaColors.ink),
            ),
          ),
          Text(
            DateFormat('MMM yyyy').format(_selectedMonth),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: CircaColors.ink,
            ),
          ),
          InkWell(
            onTap: canGoNext
                ? () => setState(() {
                      _selectedMonth = DateTime(
                          _selectedMonth.year, _selectedMonth.month + 1, 1);
                      _selectedCell = null;
                      _selectedSparklineTracker = null;
                    })
                : null,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Icon(
                Icons.chevron_right,
                size: 16,
                color: canGoNext ? CircaColors.ink : CircaColors.line,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSymbolLegendBar(
    List<TrackerDefinition> visibleTrackers, {
    required bool isPortrait,
  }) {
    if (visibleTrackers.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 32,
      padding: EdgeInsets.symmetric(horizontal: isPortrait ? 12 : 16),
      decoration: const BoxDecoration(
        color: CircaColors.paper,
        border: Border(bottom: BorderSide(color: CircaColors.line, width: 1)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: visibleTrackers.length,
        separatorBuilder: (_, _) => SizedBox(width: isPortrait ? 12 : 14),
        itemBuilder: (context, idx) {
          final tracker = visibleTrackers[idx];
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TrackerSymbolWidget(
                shape: tracker.shape,
                color: tracker.color,
                size: 13,
              ),
              const SizedBox(width: 5),
              Text(
                tracker.label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: CircaColors.ink,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFilterPanel(
    List<TrackerDefinition> modeTrackers,
    List<ChartDayEntry> days, {
    required bool isPortrait,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isPortrait ? 12 : 16,
        vertical: 10,
      ),
      decoration: const BoxDecoration(
        color: CircaColors.accentSoft,
        border: Border(bottom: BorderSide(color: CircaColors.line, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 2,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Text(
                  'Filter tracked logs',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: CircaColors.brandSage,
                  ),
                ),
              ),
              Wrap(
                spacing: 2,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _showActiveOnly = !_showActiveOnly;
                      });
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      _showActiveOnly
                          ? 'Active in range: ON'
                          : 'Active in range: OFF',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: CircaColors.brandSage,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _enabledTrackerIds =
                            modeTrackers.map((t) => t.id).toSet();
                        _showActiveOnly = false;
                      });
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text(
                      'Show all',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: CircaColors.brandSage,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _enabledTrackerIds.clear();
                        _selectedCell = null;
                      });
                    },
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text(
                      'Clear',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: CircaColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: modeTrackers.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, i) {
                final tracker = modeTrackers[i];
                final isSelected = _enabledTrackerIds.contains(tracker.id);
                return FilterChip(
                  avatar: TrackerSymbolWidget(
                    shape: tracker.shape,
                    color: isSelected ? Colors.white : tracker.color,
                    size: 13,
                  ),
                  label: Text(
                    tracker.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? Colors.white : CircaColors.ink,
                    ),
                  ),
                  selected: isSelected,
                  showCheckmark: false,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _enabledTrackerIds.add(tracker.id);
                      } else {
                        _enabledTrackerIds.remove(tracker.id);
                      }
                      _selectedCell = null;
                    });
                  },
                  selectedColor: CircaColors.brandSage,
                  backgroundColor: CircaColors.paper,
                  side: const BorderSide(color: CircaColors.line),
                  visualDensity: VisualDensity.compact,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyFilterState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.filter_list_off,
              color: CircaColors.muted, size: 28),
          const SizedBox(height: 8),
          const Text(
            'No tracked logs selected',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: CircaColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () {
              final modeTrackers = ChartTrackerRegistry.trackersForMode(
                _mode,
                profile: widget.storage.profile,
              );
              setState(() {
                _enabledTrackerIds = modeTrackers.map((t) => t.id).toSet();
                _showActiveOnly = false;
              });
            },
            child: const Text(
              'Show all tracked logs',
              style: TextStyle(color: CircaColors.brandSage),
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _buildMatrixChart(
    List<ChartDayEntry> days,
    List<TrackerDefinition> visibleTrackers, {
    required bool isPortrait,
    required double yAxisWidth,
    required double dayColWidth,
  }) {
    final gridWidth = days.length * dayColWidth;
    final todayNorm = _normalizeDate(AppClock.now());

    return GestureDetector(
      onTap: () {
        if (_selectedCell != null || _selectedSparklineTracker != null) {
          setState(() {
            _selectedCell = null;
            _selectedSparklineTracker = null;
          });
        }
      },
      child: Column(
        children: [
          // Pinned X-axis Day Header Row
          SizedBox(
            height: _xAxisHeaderHeight,
            child: Row(
              children: [
                // Top-left Y-axis header cell
                Container(
                  width: yAxisWidth,
                  height: _xAxisHeaderHeight,
                  padding: EdgeInsets.symmetric(horizontal: isPortrait ? 10 : 14),
                  alignment: Alignment.centerLeft,
                  decoration: const BoxDecoration(
                    color: CircaColors.warmCream,
                    border: Border(
                      right: BorderSide(color: CircaColors.line, width: 1.5),
                      bottom: BorderSide(color: CircaColors.line, width: 1.5),
                    ),
                  ),
                  child: Text(
                    'Tracked logs',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isPortrait ? 11.5 : 12,
                      fontWeight: FontWeight.w700,
                      color: CircaColors.brandSage,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                // Horizontally scrollable Day X-axis headers
                Expanded(
                  child: SingleChildScrollView(
                    controller: _headerHorizontalCtrl,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: gridWidth,
                      height: _xAxisHeaderHeight,
                      child: Row(
                        children: days.map((day) {
                          final isToday = day.date.isAtSameMomentAs(todayNorm);
                          return Container(
                            width: dayColWidth,
                            height: _xAxisHeaderHeight,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isToday
                                  ? CircaColors.accentSoft
                                  : CircaColors.warmCream,
                              border: const Border(
                                right: BorderSide(
                                    color: CircaColors.line, width: 0.7),
                                bottom: BorderSide(
                                    color: CircaColors.line, width: 1.5),
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  day.primaryLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isToday
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: isToday
                                        ? CircaColors.brandSage
                                        : CircaColors.ink,
                                  ),
                                ),
                                Text(
                                  day.secondaryLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 9,
                                    color: CircaColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Vertically scrollable Matrix Body
          Expanded(
            child: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Pinned Left Y-axis Tracked Logs Column
                  SizedBox(
                    width: yAxisWidth,
                    child: Column(
                      children: [
                        for (int r = 0; r < visibleTrackers.length; r++)
                          _buildYAxisCell(
                            visibleTrackers[r],
                            r,
                            isPortrait: isPortrait,
                            yAxisWidth: yAxisWidth,
                          ),
                      ],
                    ),
                  ),
                  // Horizontally scrollable Symbol Grid
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _gridHorizontalCtrl,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: gridWidth,
                        child: Column(
                          children: [
                            for (int r = 0; r < visibleTrackers.length; r++)
                              _buildMatrixRow(
                                visibleTrackers[r],
                                r,
                                days,
                                todayNorm,
                                dayColWidth: dayColWidth,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  TrackerSparklineSeries _buildSparklineSeries(
    TrackerDefinition tracker,
    List<ChartDayEntry> days,
    List<DayLog> allLogs,
  ) {
    if (_timeRange == ChartTimeRange.currentCycle && _mode == ChartMode.cycle) {
      return TrackerSparklineSeries.fromCycleDays(
        tracker: tracker,
        days: days,
        allLogs: allLogs,
      );
    }
    if (_timeRange == ChartTimeRange.customRange && _customRange != null) {
      return TrackerSparklineSeries.fromCustomRange(
        tracker: tracker,
        range: _customRange!,
        allLogs: allLogs,
      );
    }
    return TrackerSparklineSeries.fromLogs(
      tracker: tracker,
      month: _activeSparklineMonth(days),
      allLogs: allLogs,
    );
  }

  DateTime _activeSparklineMonth(List<ChartDayEntry> days) {
    if (_timeRange == ChartTimeRange.monthly) {
      return _selectedMonth;
    }
    if (days.isNotEmpty) {
      final ref = days.last.date;
      return DateTime(ref.year, ref.month, 1);
    }
    final now = AppClock.now();
    return DateTime(now.year, now.month, 1);
  }

  Widget _buildYAxisCell(
    TrackerDefinition tracker,
    int rowIndex, {
    required bool isPortrait,
    required double yAxisWidth,
  }) {
    final isSelected = _selectedSparklineTracker?.id == tracker.id;
    final bg = isSelected
        ? CircaColors.accentSoft
        : (rowIndex.isEven ? CircaColors.warmCream : const Color(0xFFF3F0E8));
    return Material(
      color: bg,
      child: InkWell(
        key: ValueKey('y_axis_label_${tracker.id}'),
        onTap: () {
          setState(() {
            _selectedCell = null;
            _selectedSparklineTracker = isSelected ? null : tracker;
          });
        },
        onLongPress: () {
          setState(() {
            _selectedCell = null;
            _selectedSparklineTracker = tracker;
          });
        },
        child: Container(
          width: yAxisWidth,
          height: _rowHeight,
          padding: EdgeInsets.symmetric(horizontal: isPortrait ? 8 : 12),
          decoration: BoxDecoration(
            border: Border(
              left: isSelected
                  ? const BorderSide(color: CircaColors.brandSage, width: 3)
                  : BorderSide.none,
              right: const BorderSide(color: CircaColors.line, width: 1.5),
              bottom: const BorderSide(color: CircaColors.line, width: 0.7),
            ),
          ),
          child: Row(
            children: [
              TrackerSymbolWidget(
                shape: tracker.shape,
                color: tracker.color,
                size: isPortrait ? 14 : 16,
              ),
              SizedBox(width: isPortrait ? 6 : 8),
              Expanded(
                child: Text(
                  tracker.label,
                  maxLines: isPortrait ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isPortrait ? 11 : 12,
                    height: 1.15,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? CircaColors.brandSage : CircaColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMatrixRow(
    TrackerDefinition tracker,
    int rowIndex,
    List<ChartDayEntry> days,
    DateTime todayNorm, {
    required double dayColWidth,
  }) {
    final rowBg =
        rowIndex.isEven ? CircaColors.warmCream : const Color(0xFFF3F0E8);
    final isBbtRow = tracker.id == 'basal_body_temp';

    return SizedBox(
      height: _rowHeight,
      child: Row(
        children: days.map((day) {
          final detail = day.log != null ? tracker.extractDetail(day.log!) : null;
          final isToday = day.date.isAtSameMomentAs(todayNorm);
          final isSelected = _selectedCell != null &&
              _selectedCell!.tracker.id == tracker.id &&
              _selectedCell!.day.date.isAtSameMomentAs(day.date);

          return Container(
            width: dayColWidth,
            height: _rowHeight,
            decoration: BoxDecoration(
              color: isSelected
                  ? CircaColors.brandSage.withValues(alpha: 0.14)
                  : (isToday
                      ? CircaColors.accentSoft.withValues(alpha: 0.45)
                      : rowBg),
              border: const Border(
                right: BorderSide(color: CircaColors.line, width: 0.7),
                bottom: BorderSide(color: CircaColors.line, width: 0.7),
              ),
            ),
            child: detail == null
                ? const SizedBox.shrink()
                : InkWell(
                    onTap: () {
                      setState(() {
                        _selectedSparklineTracker = null;
                        if (isSelected) {
                          _selectedCell = null;
                        } else {
                          _selectedCell = SelectedCellInspection(
                            day: day,
                            tracker: tracker,
                            detail: detail,
                          );
                        }
                      });
                    },
                    child: Center(
                      child: isBbtRow
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 3,
                              ),
                              decoration: isSelected
                                  ? BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: CircaColors.brandSage,
                                        width: 1.5,
                                      ),
                                    )
                                  : null,
                              child: Text(
                                detail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF3B5247),
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            )
                          : Container(
                              padding: const EdgeInsets.all(4),
                              decoration: isSelected
                                  ? BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: CircaColors.brandSage,
                                        width: 1.5,
                                      ),
                                    )
                                  : null,
                              child: TrackerSymbolWidget(
                                shape: tracker.shape,
                                color: tracker.color,
                                size: 17,
                              ),
                            ),
                    ),
                  ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildInspectionCallout(
    SelectedCellInspection inspection, {
    required double maxWidth,
  }) {
    return Positioned(
      right: 16,
      bottom: 12,
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(14),
        color: CircaColors.paper,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: CircaColors.paper,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: CircaColors.brandSage, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: TrackerSymbolWidget(
                  shape: inspection.tracker.shape,
                  color: inspection.tracker.color,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      inspection.day.fullDayLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: CircaColors.brandSage,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      inspection.tracker.label,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: CircaColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      inspection.detail,
                      style: const TextStyle(
                        fontSize: 12,
                        color: CircaColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => setState(() => _selectedCell = null),
                borderRadius: BorderRadius.circular(12),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.close, size: 16, color: CircaColors.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenopausePlaceholder() {
    final config =
        widget.menopausePlaceholder ?? MenopausePlaceholderConfig.defaultConfig;

    return Container(
      color: CircaColors.warmCream,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 640),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: CircaColors.paper,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: CircaColors.brandSage.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: CircaColors.accentSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.spa_outlined,
                  size: 30,
                  color: CircaColors.brandSage,
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      config.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: CircaColors.brandSage,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      config.subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: CircaColors.muted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: config.placeholderTrackers.map((t) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: CircaColors.warmCream,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: CircaColors.line),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TrackerSymbolWidget(
                                shape: t.shape,
                                color: t.color,
                                size: 13,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                t.label,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: CircaColors.ink,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
