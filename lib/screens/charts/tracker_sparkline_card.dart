import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/day_log.dart';
import '../../theme/colors.dart';
import '../../utils/cycle_math.dart';
import 'chart_tracker_models.dart';
import 'tracker_symbol_painter.dart';

/// How a tracker's values should be plotted on the sparkline.
enum SparklineSeriesKind {
  /// Continuous numeric values (e.g., Basal Body Temp).
  numeric,

  /// Ordered severity/state levels (e.g., Mild / Moderate / Severe, Bleeding flow).
  ordinal,

  /// Presence / toggle logs plotted as a clean 0/1 step & point trend.
  binary,
}

/// A single calendar day's plotted data point within an active sparkline window.
class SparklinePoint {
  final int index;
  final DateTime date;
  final String inspectLabel;
  final double? value;
  final String? rawDetail;

  const SparklinePoint({
    required this.index,
    required this.date,
    required this.inspectLabel,
    required this.value,
    required this.rawDetail,
  });

  int get day => date.day;
  bool get isLogged => rawDetail != null;
}

/// Sparkline series derived from [DayLog] entries for a [TrackerDefinition]
/// across the active time scale (Cycle, Month, or Custom Range).
class TrackerSparklineSeries {
  final TrackerDefinition tracker;
  final String contextLabel;
  final List<String> xAxisLabels;
  final SparklineSeriesKind kind;
  final List<SparklinePoint> points;
  final double minY;
  final double maxY;
  final String minLabel;
  final String midLabel;
  final String maxLabel;

  const TrackerSparklineSeries({
    required this.tracker,
    required this.contextLabel,
    required this.xAxisLabels,
    required this.kind,
    required this.points,
    required this.minY,
    required this.maxY,
    required this.minLabel,
    this.midLabel = '',
    required this.maxLabel,
  });

  int get daysInMonth => points.length;
  int get loggedCount => points.where((p) => p.isLogged).length;

  /// Groups logged points into contiguous runs of consecutive calendar days,
  /// leaving unlogged gaps unbridged.
  List<List<SparklinePoint>> get contiguousLoggedRuns {
    final runs = <List<SparklinePoint>>[];
    var current = <SparklinePoint>[];
    for (final pt in points) {
      if (pt.value != null) {
        current.add(pt);
      } else if (current.isNotEmpty) {
        runs.add(current);
        current = <SparklinePoint>[];
      }
    }
    if (current.isNotEmpty) {
      runs.add(current);
    }
    return runs;
  }

  /// Builds a full-month [TrackerSparklineSeries] for [tracker] across [month].
  factory TrackerSparklineSeries.fromLogs({
    required TrackerDefinition tracker,
    required DateTime month,
    required List<DayLog> allLogs,
  }) {
    final normalizedMonth = DateTime(month.year, month.month, 1);
    final daysInMonth =
        DateTime(normalizedMonth.year, normalizedMonth.month + 1, 0).day;
    final dateFmt = DateFormat('MMM d');
    final dates = List.generate(
      daysInMonth,
      (i) => DateTime(normalizedMonth.year, normalizedMonth.month, i + 1),
    );
    return TrackerSparklineSeries._fromDates(
      tracker: tracker,
      dates: dates,
      allLogs: allLogs,
      contextLabel: DateFormat('MMM yyyy').format(normalizedMonth),
      xAxisLabels: ['1', '10', '20', '$daysInMonth'],
      inspectLabelBuilder: (i, d) => dateFmt.format(d),
    );
  }

  /// Builds a [TrackerSparklineSeries] synced to a Cycle window ([days]).
  factory TrackerSparklineSeries.fromCycleDays({
    required TrackerDefinition tracker,
    required List<ChartDayEntry> days,
    required List<DayLog> allLogs,
  }) {
    if (days.isEmpty) {
      return TrackerSparklineSeries.fromLogs(
        tracker: tracker,
        month: DateTime.now(),
        allLogs: allLogs,
      );
    }
    final dates = days.map((d) => d.date).toList();
    final fmt = DateFormat('MMM d');
    final startStr = fmt.format(dates.first);
    final endStr = fmt.format(dates.last);
    final contextLabel = dates.length == 1
        ? 'Cycle · $startStr'
        : 'Cycle · $startStr – $endStr';

    return TrackerSparklineSeries._fromDates(
      tracker: tracker,
      dates: dates,
      allLogs: allLogs,
      contextLabel: contextLabel,
      xAxisLabels: _evenlySpacedLabels(
        days.length,
        (idx) => days[idx].primaryLabel,
      ),
      inspectLabelBuilder: (i, d) => '${days[i].primaryLabel} · ${fmt.format(d)}',
    );
  }

  /// Builds a [TrackerSparklineSeries] synced to a custom [DateTimeRange].
  factory TrackerSparklineSeries.fromCustomRange({
    required TrackerDefinition tracker,
    required DateTimeRange range,
    required List<DayLog> allLogs,
  }) {
    final start = CycleMath.normalizeDate(range.start);
    final end = CycleMath.normalizeDate(range.end);
    final totalDays = math.max(1, CycleMath.daysBetween(start, end) + 1);
    final dates = List.generate(
      totalDays,
      (i) => CycleMath.addDays(start, i),
    );
    final fmt = DateFormat('MMM d');
    final contextLabel = totalDays == 1
        ? fmt.format(start)
        : '${fmt.format(start)} – ${fmt.format(end)}';

    return TrackerSparklineSeries._fromDates(
      tracker: tracker,
      dates: dates,
      allLogs: allLogs,
      contextLabel: contextLabel,
      xAxisLabels: _evenlySpacedLabels(
        dates.length,
        (idx) => fmt.format(dates[idx]),
      ),
      inspectLabelBuilder: (i, d) => fmt.format(d),
    );
  }

  factory TrackerSparklineSeries._fromDates({
    required TrackerDefinition tracker,
    required List<DateTime> dates,
    required List<DayLog> allLogs,
    required String contextLabel,
    required List<String> xAxisLabels,
    required String Function(int index, DateTime date) inspectLabelBuilder,
  }) {
    final logsByDate = <DateTime, DayLog>{};
    for (final log in allLogs) {
      logsByDate[CycleMath.normalizeDate(log.date)] = log;
    }

    final spec = _specForTracker(tracker.id);
    final rawPoints = <SparklinePoint>[];

    for (int i = 0; i < dates.length; i++) {
      final date = CycleMath.normalizeDate(dates[i]);
      final log = logsByDate[date];
      final detail = log != null ? tracker.extractDetail(log) : null;
      double? value;

      if (spec.kind == SparklineSeriesKind.binary) {
        value = detail != null ? 1.0 : 0.0;
      } else if (detail != null && log != null) {
        value = _extractNumericValue(tracker.id, log, detail);
      }

      rawPoints.add(SparklinePoint(
        index: i,
        date: date,
        inspectLabel: inspectLabelBuilder(i, date),
        value: value,
        rawDetail: detail,
      ));
    }

    double minY = spec.minY;
    double maxY = spec.maxY;
    String minLabel = spec.minLabel;
    String midLabel = spec.midLabel;
    String maxLabel = spec.maxLabel;

    if (spec.kind == SparklineSeriesKind.numeric) {
      final loggedValues = rawPoints
          .where((p) => p.value != null)
          .map((p) => p.value!)
          .toList();
      if (loggedValues.isNotEmpty) {
        final actualMin = loggedValues.reduce(math.min);
        final actualMax = loggedValues.reduce(math.max);
        final span = actualMax - actualMin;
        if (span < 0.05) {
          minY = actualMin - 0.5;
          maxY = actualMax + 0.5;
          midLabel = '';
        } else {
          final pad = span * 0.18;
          minY = actualMin - pad;
          maxY = actualMax + pad;
          midLabel = '${((actualMin + actualMax) / 2).toStringAsFixed(1)}°';
        }
        minLabel = '${actualMin.toStringAsFixed(1)}°';
        maxLabel = '${actualMax.toStringAsFixed(1)}°';
      } else {
        minY = 36.0;
        maxY = 37.5;
        minLabel = '';
        midLabel = '';
        maxLabel = '';
      }
    }

    return TrackerSparklineSeries(
      tracker: tracker,
      contextLabel: contextLabel,
      xAxisLabels: xAxisLabels,
      kind: spec.kind,
      points: rawPoints,
      minY: minY,
      maxY: maxY,
      minLabel: minLabel,
      midLabel: midLabel,
      maxLabel: maxLabel,
    );
  }

  static List<String> _evenlySpacedLabels(
    int count,
    String Function(int idx) labelAt,
  ) {
    if (count <= 0) return const [];
    if (count <= 4) {
      return List.generate(count, labelAt);
    }
    final indices = <int>[
      0,
      ((count - 1) / 3).round(),
      (((count - 1) * 2) / 3).round(),
      count - 1,
    ];
    return indices.map(labelAt).toList();
  }

  static _SeriesSpec _specForTracker(String trackerId) {
    switch (trackerId) {
      case 'basal_body_temp':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.numeric,
          minY: 36.0,
          maxY: 37.5,
          minLabel: '',
          maxLabel: '',
        );
      case 'bleeding_flow':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.ordinal,
          minY: 1.0,
          maxY: 4.0,
          minLabel: 'Spotting',
          midLabel: 'Medium',
          maxLabel: 'Heavy',
        );
      case 'discharge':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.ordinal,
          minY: 1.0,
          maxY: 2.0,
          minLabel: 'A little',
          maxLabel: 'Noticeable',
        );
      case 'cramps':
      case 'fatigue':
      case 'headaches':
      case 'bloating':
      case 'breast_tenderness':
      case 'nausea':
      case 'skin_acne':
      case 'pain':
      case 'menopause_hot_flashes':
      case 'menopause_night_sweats':
      case 'menopause_joint_stiffness':
      case 'menopause_brain_fog':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.ordinal,
          minY: 1.0,
          maxY: 3.0,
          minLabel: 'Mild',
          midLabel: 'Moderate',
          maxLabel: 'Severe',
        );
      case 'sleep':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.ordinal,
          minY: 1.0,
          maxY: 3.0,
          minLabel: 'Poorly',
          midLabel: 'Restless',
          maxLabel: 'Well',
        );
      case 'energy':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.ordinal,
          minY: 1.0,
          maxY: 3.0,
          minLabel: 'Low',
          midLabel: 'Normal',
          maxLabel: 'High',
        );
      case 'libido':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.ordinal,
          minY: 1.0,
          maxY: 2.0,
          minLabel: 'Lower',
          maxLabel: 'Higher',
        );
      case 'appetite':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.ordinal,
          minY: 1.0,
          maxY: 2.0,
          minLabel: 'Decreased',
          maxLabel: 'Increased',
        );
      case 'mood_changes':
        return const _SeriesSpec(
          kind: SparklineSeriesKind.ordinal,
          minY: 1.0,
          maxY: 3.0,
          minLabel: 'Low',
          maxLabel: 'Positive',
        );
      default:
        return const _SeriesSpec(
          kind: SparklineSeriesKind.binary,
          minY: 0.0,
          maxY: 1.0,
          minLabel: '0',
          maxLabel: '1',
        );
    }
  }

  static double? _extractNumericValue(
    String trackerId,
    DayLog log,
    String detail,
  ) {
    if (trackerId == 'basal_body_temp') {
      return log.basalBodyTemperature;
    }

    if (trackerId == 'bleeding_flow') {
      switch (log.bleedingFlowLevel) {
        case 'Spotting':
          return 1.0;
        case 'Light':
          return 2.0;
        case 'Medium':
          return 3.0;
        case 'Heavy':
          return 4.0;
      }
      final spotting = log.symptoms['Spotting'];
      if (spotting != null && spotting.isNotEmpty) {
        return spotting == 'Moderate' ? 1.5 : 1.0;
      }
      if (log.periodStarted) return 2.0;
      if (log.periodEnded) return 1.0;
      return 1.0;
    }

    if (trackerId == 'discharge') {
      switch (log.dischargeAmount) {
        case 'A little':
        case 'Light':
          return 1.0;
        case 'Noticeable':
        case 'Moderate':
        case 'Heavy':
          return 2.0;
      }
      return 1.0;
    }

    final normalized = detail.trim().toLowerCase();
    switch (normalized) {
      case 'mild':
      case 'light':
      case 'poorly':
      case 'low':
      case 'lower':
      case 'decreased':
        return 1.0;
      case 'anxious':
        return 1.5;
      case 'moderate':
      case 'medium':
      case 'restless':
      case 'normal':
      case 'irritable':
        return 2.0;
      case 'higher':
      case 'increased':
        return 2.0;
      case 'severe':
      case 'heavy':
      case 'slept well':
      case 'high':
      case 'positive':
        return 3.0;
    }

    return 1.0;
  }
}

class _SeriesSpec {
  final SparklineSeriesKind kind;
  final double minY;
  final double maxY;
  final String minLabel;
  final String midLabel;
  final String maxLabel;

  const _SeriesSpec({
    required this.kind,
    required this.minY,
    required this.maxY,
    required this.minLabel,
    this.midLabel = '',
    required this.maxLabel,
  });
}

/// Compact floating sparkline card shown when tapping or holding a Tracked logs row label.
class TrackerSparklineCard extends StatefulWidget {
  final TrackerSparklineSeries series;
  final VoidCallback onClose;
  final double maxWidth;

  const TrackerSparklineCard({
    super.key,
    required this.series,
    required this.onClose,
    this.maxWidth = 360,
  });

  @override
  State<TrackerSparklineCard> createState() => _TrackerSparklineCardState();
}

class _TrackerSparklineCardState extends State<TrackerSparklineCard> {
  int? _inspectedIndex;

  @override
  void didUpdateWidget(covariant TrackerSparklineCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.series.tracker.id != widget.series.tracker.id ||
        oldWidget.series.contextLabel != widget.series.contextLabel ||
        oldWidget.series.points.length != widget.series.points.length) {
      _inspectedIndex = null;
    }
  }

  void _updateInspectedFromDx(double dx, double chartWidth) {
    final count = widget.series.points.length;
    if (chartWidth <= 0 || count <= 0) return;
    final ratio = (dx / chartWidth).clamp(0.0, 1.0);
    final idx = count == 1 ? 0 : (ratio * (count - 1)).round();
    if (_inspectedIndex != idx) {
      setState(() => _inspectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final series = widget.series;
    final inspectedPoint = _inspectedIndex != null &&
            _inspectedIndex! >= 0 &&
            _inspectedIndex! < series.points.length
        ? series.points[_inspectedIndex!]
        : null;

    final subtitleText = inspectedPoint != null
        ? '${inspectedPoint.inspectLabel} · ${inspectedPoint.rawDetail ?? 'No log'}'
        : '${series.loggedCount} ${series.loggedCount == 1 ? 'day' : 'days'} logged';

    return GestureDetector(
      // Absorb taps inside the card so outside-tap dismissal doesn't fire.
      onTap: () {},
      child: Container(
        key: const ValueKey('tracker_sparkline_card'),
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: CircaColors.warmCream,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: CircaColors.brandSage.withValues(alpha: 0.28),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.11),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Icon, Tracker Name, Active Context / Scrubbed Value, Close ×
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: CircaColors.paper,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: CircaColors.line),
                  ),
                  alignment: Alignment.center,
                  child: TrackerSymbolWidget(
                    shape: series.tracker.shape,
                    color: series.tracker.color,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              series.tracker.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: CircaColors.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: CircaColors.accentSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              series.contextLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: CircaColors.brandSage,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitleText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: inspectedPoint != null
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: inspectedPoint != null
                              ? CircaColors.brandSage
                              : CircaColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  key: const ValueKey('sparkline_close_button'),
                  onTap: widget.onClose,
                  borderRadius: BorderRadius.circular(14),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close,
                      size: 17,
                      color: CircaColors.brandSage,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Sparkline chart area
            Container(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
              decoration: BoxDecoration(
                color: CircaColors.paper,
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: CircaColors.line.withValues(alpha: 0.85)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (series.loggedCount == 0)
                    SizedBox(
                      height: 68,
                      child: Center(
                        child: Text(
                          'No entries logged in ${series.contextLabel}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: CircaColors.muted,
                          ),
                        ),
                      ),
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (series.maxLabel.isNotEmpty ||
                            series.midLabel.isNotEmpty ||
                            series.minLabel.isNotEmpty)
                          SizedBox(
                            height: 72,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    series.maxLabel,
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                      color: CircaColors.muted,
                                    ),
                                  ),
                                  if (series.midLabel.isNotEmpty)
                                    Text(
                                      series.midLabel,
                                      style: const TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w600,
                                        color: CircaColors.muted,
                                      ),
                                    ),
                                  Text(
                                    series.minLabel,
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                      color: CircaColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              return GestureDetector(
                                key: const ValueKey('sparkline_touch_area'),
                                behavior: HitTestBehavior.opaque,
                                onTapDown: (d) => _updateInspectedFromDx(
                                  d.localPosition.dx,
                                  constraints.maxWidth,
                                ),
                                onHorizontalDragStart: (d) =>
                                    _updateInspectedFromDx(
                                  d.localPosition.dx,
                                  constraints.maxWidth,
                                ),
                                onHorizontalDragUpdate: (d) =>
                                    _updateInspectedFromDx(
                                  d.localPosition.dx,
                                  constraints.maxWidth,
                                ),
                                child: SizedBox(
                                  height: 72,
                                  width: double.infinity,
                                  child: CustomPaint(
                                    painter: _SparklinePainter(
                                      series: series,
                                      inspectedIndex: _inspectedIndex,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 5),
                  _buildXAxisLabels(series),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildXAxisLabels(TrackerSparklineSeries series) {
    final hasYLabels = series.loggedCount > 0 &&
        (series.maxLabel.isNotEmpty ||
            series.midLabel.isNotEmpty ||
            series.minLabel.isNotEmpty);

    return Padding(
      padding: EdgeInsets.only(left: hasYLabels ? 42 : 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: series.xAxisLabels
            .map(
              (label) => Text(
                label,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: CircaColors.muted,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final TrackerSparklineSeries series;
  final int? inspectedIndex;

  const _SparklinePainter({
    required this.series,
    required this.inspectedIndex,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const double padV = 6.0;
    const double padH = 4.0;
    final plotW = math.max(1.0, size.width - padH * 2);
    final plotH = math.max(1.0, size.height - padV * 2);
    final count = series.points.length;

    double xForIndex(int index) {
      if (count <= 1) return padH + plotW / 2;
      return padH + (index / (count - 1)) * plotW;
    }

    double yForValue(double v) {
      final span = series.maxY - series.minY;
      if (span.abs() < 1e-6) return padV + plotH / 2;
      final norm = ((v - series.minY) / span).clamp(0.0, 1.0);
      return padV + plotH - norm * plotH;
    }

    // Subtle horizontal guide lines (top, mid, bottom)
    final gridPaint = Paint()
      ..color = CircaColors.line.withValues(alpha: 0.55)
      ..strokeWidth = 0.8;
    for (final frac in [0.0, 0.5, 1.0]) {
      final y = padV + plotH * frac;
      canvas.drawLine(Offset(padH, y), Offset(padH + plotW, y), gridPaint);
    }

    final lineColor = CircaColors.brandSage;
    final accentColor = series.tracker.color;

    if (series.kind == SparklineSeriesKind.binary) {
      _paintBinaryStepTrend(
        canvas,
        xForIndex: xForIndex,
        yForValue: yForValue,
        lineColor: lineColor,
        dotColor: accentColor,
      );
    } else {
      _paintContinuousTrend(
        canvas,
        xForIndex: xForIndex,
        yForValue: yForValue,
        bottomY: padV + plotH,
        lineColor: lineColor,
        dotColor: accentColor,
      );
    }

    // Inspected point vertical hairline + highlight ring
    if (inspectedIndex != null &&
        inspectedIndex! >= 0 &&
        inspectedIndex! < series.points.length) {
      final pt = series.points[inspectedIndex!];
      final ix = xForIndex(pt.index);
      final guide = Paint()
        ..color = CircaColors.brandSage.withValues(alpha: 0.45)
        ..strokeWidth = 1.2;
      canvas.drawLine(Offset(ix, padV - 2), Offset(ix, padV + plotH + 2), guide);

      if (pt.value != null) {
        final iy = yForValue(pt.value!);
        canvas.drawCircle(
          Offset(ix, iy),
          5.5,
          Paint()..color = CircaColors.warmCream,
        );
        canvas.drawCircle(
          Offset(ix, iy),
          5.5,
          Paint()
            ..color = CircaColors.brandSage
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
        canvas.drawCircle(
          Offset(ix, iy),
          2.6,
          Paint()..color = pt.isLogged ? accentColor : CircaColors.muted,
        );
      }
    }
  }

  void _paintBinaryStepTrend(
    Canvas canvas, {
    required double Function(int index) xForIndex,
    required double Function(double value) yForValue,
    required Color lineColor,
    required Color dotColor,
  }) {
    if (series.points.isEmpty) return;

    final stepPath = Path();
    for (int i = 0; i < series.points.length; i++) {
      final pt = series.points[i];
      final x = xForIndex(pt.index);
      final y = yForValue(pt.value ?? 0.0);
      if (i == 0) {
        stepPath.moveTo(x, y);
      } else {
        final prevY = yForValue(series.points[i - 1].value ?? 0.0);
        // Horizontal-then-vertical step avoids diagonal fake spikes across unlogged days.
        stepPath.lineTo(x, prevY);
        if ((y - prevY).abs() > 0.5) {
          stepPath.lineTo(x, y);
        }
      }
    }

    canvas.drawPath(
      stepPath,
      Paint()
        ..color = lineColor.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round,
    );

    final dotFill = Paint()..color = dotColor;
    final dotBorder = Paint()
      ..color = CircaColors.paper
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;

    for (final pt in series.points) {
      if (!pt.isLogged) continue;
      final center = Offset(xForIndex(pt.index), yForValue(1.0));
      canvas.drawCircle(center, 3.6, dotFill);
      canvas.drawCircle(center, 3.6, dotBorder);
    }
  }

  void _paintContinuousTrend(
    Canvas canvas, {
    required double Function(int index) xForIndex,
    required double Function(double value) yForValue,
    required double bottomY,
    required Color lineColor,
    required Color dotColor,
  }) {
    final pointRuns = series.contiguousLoggedRuns;
    if (pointRuns.isEmpty) return;

    final runs = pointRuns
        .map(
          (run) => run
              .map((pt) => Offset(xForIndex(pt.index), yForValue(pt.value!)))
              .toList(),
        )
        .toList();

    final linePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final run in runs) {
      if (run.length < 2) continue;

      final linePath = Path()..moveTo(run.first.dx, run.first.dy);
      final fillPath = Path()
        ..moveTo(run.first.dx, bottomY)
        ..lineTo(run.first.dx, run.first.dy);

      for (int i = 1; i < run.length; i++) {
        linePath.lineTo(run[i].dx, run[i].dy);
        fillPath.lineTo(run[i].dx, run[i].dy);
      }
      fillPath
        ..lineTo(run.last.dx, bottomY)
        ..close();

      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              lineColor.withValues(alpha: 0.20),
              lineColor.withValues(alpha: 0.02),
            ],
          ).createShader(
            Rect.fromLTWH(
              run.first.dx,
              0,
              math.max(1.0, run.last.dx - run.first.dx),
              bottomY,
            ),
          ),
      );

      canvas.drawPath(linePath, linePaint);
    }

    final dotFill = Paint()..color = dotColor;
    final dotBorder = Paint()
      ..color = CircaColors.paper
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    for (final run in runs) {
      for (final offset in run) {
        canvas.drawCircle(offset, 3.6, dotFill);
        canvas.drawCircle(offset, 3.6, dotBorder);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.series != series ||
        oldDelegate.inspectedIndex != inspectedIndex;
  }
}
