import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/day_log.dart';
import '../../services/storage_service.dart';
import '../../theme/colors.dart';
import '../../utils/app_clock.dart';
import '../../utils/cycle_extractor.dart';
import '../../utils/pregnancy_math.dart';
import 'chart_tracker_models.dart';
import 'tracker_symbol_painter.dart';

enum ChartTimeRange {
  currentCycle,
  last30Days,
  monthly,
  customRange,
}

class ChartsTrackedLogsTab extends StatefulWidget {
  final StorageService storage;
  final ChartMode? modeOverride;
  final bool isUprightFallback;
  final MenopausePlaceholderConfig? menopausePlaceholder;

  const ChartsTrackedLogsTab({
    super.key,
    required this.storage,
    this.modeOverride,
    this.isUprightFallback = false,
    this.menopausePlaceholder,
  });

  @override
  State<ChartsTrackedLogsTab> createState() => _ChartsTrackedLogsTabState();
}

class _ChartsTrackedLogsTabState extends State<ChartsTrackedLogsTab> {
  static const double _yAxisWidth = 176.0;
  static const double _dayColWidth = 58.0;
  static const double _rowHeight = 38.0;
  static const double _xAxisHeaderHeight = 48.0;

  late ChartTimeRange _timeRange;
  late DateTime _selectedMonth;
  DateTimeRange? _customRange;
  bool _showFilterDrawer = false;
  bool _showActiveOnly = false;
  Set<String> _enabledTrackerIds = {};
  SelectedCellInspection? _selectedCell;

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
        : ChartTimeRange.last30Days;

    _initTrackerSelection();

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
      _timeRange = _mode == ChartMode.cycle
          ? ChartTimeRange.currentCycle
          : ChartTimeRange.last30Days;
      _initTrackerSelection();
    }
  }

  @override
  void dispose() {
    _headerHorizontalCtrl.dispose();
    _gridHorizontalCtrl.dispose();
    super.dispose();
  }

  void _initTrackerSelection() {
    final available = ChartTrackerRegistry.trackersForMode(_mode);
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
    final totalDays = endDate.difference(startDate).inDays + 1;
    final lmp = profile?.lastPeriod != null
        ? _normalizeDate(profile!.lastPeriod!)
        : null;

    for (int i = 0; i < totalDays; i++) {
      final date = startDate.add(Duration(days: i));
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
        final cycleDay = date.difference(cycleStart).inDays + 1;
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
    final initial = _customRange ??
        DateTimeRange(
          start: now.subtract(const Duration(days: 20)),
          end: now,
        );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: initial,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: CircaColors.brandSage,
              onPrimary: Colors.white,
              surface: CircaColors.warmCream,
              onSurface: CircaColors.ink,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && mounted) {
      setState(() {
        _customRange = picked;
        _timeRange = ChartTimeRange.customRange;
        _selectedCell = null;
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
    final modeTrackers = ChartTrackerRegistry.trackersForMode(_mode);

    final visibleTrackers = modeTrackers.where((t) {
      if (!_enabledTrackerIds.contains(t.id)) return false;
      if (_showActiveOnly) {
        return days.any((d) => d.log != null && t.extractDetail(d.log!) != null);
      }
      return true;
    }).toList();

    return Container(
      color: CircaColors.warmCream,
      child: Stack(
        children: [
          Column(
            children: [
              _buildTopControlBar(modeTrackers, visibleTrackers),
              _buildSymbolLegendBar(visibleTrackers),
              if (_showFilterDrawer) _buildFilterPanel(modeTrackers, days),
              Expanded(
                child: visibleTrackers.isEmpty
                    ? _buildEmptyFilterState()
                    : _buildMatrixChart(days, visibleTrackers),
              ),
            ],
          ),
          if (_selectedCell != null) _buildInspectionCallout(_selectedCell!),
        ],
      ),
    );
  }

  Widget _buildTopControlBar(
    List<TrackerDefinition> modeTrackers,
    List<TrackerDefinition> visibleTrackers,
  ) {
    final segments = <ButtonSegment<ChartTimeRange>>[
      if (_mode == ChartMode.cycle)
        const ButtonSegment(
          value: ChartTimeRange.currentCycle,
          label: Text('Cycle'),
        ),
      const ButtonSegment(
        value: ChartTimeRange.last30Days,
        label: Text('30 Days'),
      ),
      const ButtonSegment(
        value: ChartTimeRange.monthly,
        label: Text('Month'),
      ),
      const ButtonSegment(
        value: ChartTimeRange.customRange,
        label: Text('Range'),
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: const BoxDecoration(
        color: CircaColors.warmCream,
        border: Border(bottom: BorderSide(color: CircaColors.line, width: 1)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SegmentedButton<ChartTimeRange>(
                        segments: segments,
                        selected: {_timeRange},
                        showSelectedIcon: false,
                        onSelectionChanged: (set) {
                          final next = set.first;
                          if (next == ChartTimeRange.customRange) {
                            _pickDateRange();
                          } else {
                            setState(() {
                              _timeRange = next;
                              _selectedCell = null;
                            });
                          }
                        },
                        style: ButtonStyle(
                          visualDensity: VisualDensity.compact,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: WidgetStateProperty.all(
                            const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                          backgroundColor:
                              WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.selected)) {
                              return CircaColors.brandSage;
                            }
                            return CircaColors.paper;
                          }),
                          foregroundColor:
                              WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.selected)) {
                              return Colors.white;
                            }
                            return CircaColors.ink;
                          }),
                          side: WidgetStateProperty.all(
                            const BorderSide(color: CircaColors.line),
                          ),
                        ),
                      ),
                      if (_timeRange == ChartTimeRange.monthly) ...[
                        const SizedBox(width: 8),
                        _buildMonthStepper(),
                      ],
                    ],
                  ),
                  const SizedBox(width: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.isUprightFallback)
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: CircaColors.accentSoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: CircaColors.brandSage
                                    .withValues(alpha: 0.25)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.screen_rotation_outlined,
                                  size: 13, color: CircaColors.brandSage),
                              SizedBox(width: 4),
                              Text(
                                'Landscape view',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: CircaColors.brandSage,
                                ),
                              ),
                            ],
                          ),
                        ),
                      FilterChip(
                        label: Text(
                          'Tracked logs (${visibleTrackers.length}/${modeTrackers.length})',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: _showFilterDrawer
                                ? Colors.white
                                : CircaColors.brandSage,
                          ),
                        ),
                        avatar: Icon(
                          Icons.tune,
                          size: 15,
                          color: _showFilterDrawer
                              ? Colors.white
                              : CircaColors.brandSage,
                        ),
                        selected: _showFilterDrawer,
                        showCheckmark: false,
                        onSelected: (val) =>
                            setState(() => _showFilterDrawer = val),
                        selectedColor: CircaColors.brandSage,
                        backgroundColor: CircaColors.paper,
                        side: const BorderSide(color: CircaColors.line),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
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

  Widget _buildSymbolLegendBar(List<TrackerDefinition> visibleTrackers) {
    if (visibleTrackers.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: CircaColors.paper,
        border: Border(bottom: BorderSide(color: CircaColors.line, width: 1)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: visibleTrackers.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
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
    List<ChartDayEntry> days,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        color: CircaColors.accentSoft,
        border: Border(bottom: BorderSide(color: CircaColors.line, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text(
                'Filter tracked logs',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: CircaColors.brandSage,
                ),
              ),
              const Spacer(),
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
                  _showActiveOnly ? 'Active in range: ON' : 'Active in range: OFF',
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
              final modeTrackers = ChartTrackerRegistry.trackersForMode(_mode);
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
    );
  }

  Widget _buildMatrixChart(
    List<ChartDayEntry> days,
    List<TrackerDefinition> visibleTrackers,
  ) {
    final gridWidth = days.length * _dayColWidth;
    final todayNorm = _normalizeDate(AppClock.now());

    return GestureDetector(
      onTap: () {
        if (_selectedCell != null) {
          setState(() => _selectedCell = null);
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
                  width: _yAxisWidth,
                  height: _xAxisHeaderHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.centerLeft,
                  decoration: const BoxDecoration(
                    color: CircaColors.warmCream,
                    border: Border(
                      right: BorderSide(color: CircaColors.line, width: 1.5),
                      bottom: BorderSide(color: CircaColors.line, width: 1.5),
                    ),
                  ),
                  child: const Text(
                    'Tracked logs',
                    style: TextStyle(
                      fontSize: 12,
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
                            width: _dayColWidth,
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
                    width: _yAxisWidth,
                    child: Column(
                      children: [
                        for (int r = 0; r < visibleTrackers.length; r++)
                          _buildYAxisCell(visibleTrackers[r], r),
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

  Widget _buildYAxisCell(TrackerDefinition tracker, int rowIndex) {
    final bg =
        rowIndex.isEven ? CircaColors.warmCream : const Color(0xFFF3F0E8);
    return Container(
      width: _yAxisWidth,
      height: _rowHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: bg,
        border: const Border(
          right: BorderSide(color: CircaColors.line, width: 1.5),
          bottom: BorderSide(color: CircaColors.line, width: 0.7),
        ),
      ),
      child: Row(
        children: [
          TrackerSymbolWidget(
            shape: tracker.shape,
            color: tracker.color,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tracker.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: CircaColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMatrixRow(
    TrackerDefinition tracker,
    int rowIndex,
    List<ChartDayEntry> days,
    DateTime todayNorm,
  ) {
    final rowBg =
        rowIndex.isEven ? CircaColors.warmCream : const Color(0xFFF3F0E8);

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
            width: _dayColWidth,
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
                      child: Container(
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

  Widget _buildInspectionCallout(SelectedCellInspection inspection) {
    return Positioned(
      right: 16,
      bottom: 12,
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(14),
        color: CircaColors.paper,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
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
