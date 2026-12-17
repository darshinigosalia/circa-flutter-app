import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../utils/cycle_math.dart';

/// Shared header (`MONTH YEAR` + `Back to Today`) and horizontal pill calendar strip
/// used by Home and Track screens so both sit at the exact same vertical position.
class CalendarStripSection extends StatelessWidget {
  final ScrollController controller;
  final DateTime anchorDate;
  final DateTime selectedDate;
  final DateTime today;
  final DateTime displayMonth;
  final bool showBackToToday;
  final VoidCallback onBackToToday;
  final CycleTimelineShading timelineShading;
  final ValueChanged<DateTime> onDateSelected;
  final int virtualCenterIndex;
  final int virtualTotalDays;

  const CalendarStripSection({
    super.key,
    required this.controller,
    required this.anchorDate,
    required this.selectedDate,
    required this.today,
    required this.displayMonth,
    required this.showBackToToday,
    required this.onBackToToday,
    required this.timelineShading,
    required this.onDateSelected,
    this.virtualCenterIndex = HorizontalDateStrip.defaultVirtualCenterIndex,
    this.virtualTotalDays = HorizontalDateStrip.defaultVirtualTotalDays,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: SizedBox(
            height: 18,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  DateFormat.yMMMM().format(displayMonth).toUpperCase(),
                  style: CircaColors.eyebrow.copyWith(
                    fontSize: 12,
                    color: CircaColors.brandSage,
                    height: 1.0,
                  ),
                ),
                if (showBackToToday)
                  GestureDetector(
                    onTap: onBackToToday,
                    child: const Text(
                      "Back to Today",
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.0,
                        fontWeight: FontWeight.w600,
                        color: CircaColors.clay,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        HorizontalDateStrip(
          controller: controller,
          anchorDate: anchorDate,
          selectedDate: selectedDate,
          today: today,
          timelineShading: timelineShading,
          onDateSelected: onDateSelected,
          virtualCenterIndex: virtualCenterIndex,
          virtualTotalDays: virtualTotalDays,
        ),
      ],
    );
  }
}

/// Shared horizontal pill calendar strip used by Home and Track screens.
///
/// Renders rounded-rectangle day pills (`52x66`, `14px` radius, `8px` gap)
/// with weekday above day number, persistent recorded/predicted period and
/// fertile window shading, and a crisp active highlight for the focused day.
class HorizontalDateStrip extends StatelessWidget {
  static const int defaultVirtualCenterIndex = 100000;
  static const int defaultVirtualTotalDays = 200000;
  static const double itemExtent = 60.0;
  static const double pillWidth = 52.0;
  static const double pillHeight = 66.0;

  final ScrollController controller;
  final DateTime anchorDate;
  final DateTime selectedDate;
  final DateTime today;
  final CycleTimelineShading timelineShading;
  final ValueChanged<DateTime> onDateSelected;
  final int virtualCenterIndex;
  final int virtualTotalDays;

  const HorizontalDateStrip({
    super.key,
    required this.controller,
    required this.anchorDate,
    required this.selectedDate,
    required this.today,
    required this.timelineShading,
    required this.onDateSelected,
    this.virtualCenterIndex = defaultVirtualCenterIndex,
    this.virtualTotalDays = defaultVirtualTotalDays,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: pillHeight,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: ListView.builder(
          controller: controller,
          scrollDirection: Axis.horizontal,
          physics: const DateStripSnapPhysics(),
          itemCount: virtualTotalDays,
          itemExtent: itemExtent,
          itemBuilder: (context, index) {
            final offsetDays = index - virtualCenterIndex;
            final date = CycleMath.addDays(anchorDate, offsetDays);
            final isFocused = date.year == selectedDate.year &&
                date.month == selectedDate.month &&
                date.day == selectedDate.day;
            final isToday = date.year == today.year &&
                date.month == today.month &&
                date.day == today.day;
            final isRecorded = timelineShading.isRecordedPeriod(date);
            final isPredicted = !isRecorded && timelineShading.isPredictedPeriod(date);
            final isFertile = !isRecorded && !isPredicted && timelineShading.isFertile(date);
            final weekdayStr = DateFormat("E").format(date).substring(0, 3).toUpperCase();
            final dayNum = date.day;

            final Color bgColor;
            if (isRecorded) {
              bgColor = CircaColors.clay.withValues(alpha: 0.16);
            } else if (isPredicted) {
              bgColor = CircaColors.clay.withValues(alpha: 0.08);
            } else if (isFertile) {
              bgColor = CircaColors.accent.withValues(alpha: 0.18);
            } else {
              bgColor = CircaColors.paper;
            }

            return GestureDetector(
              onTap: () => onDateSelected(date),
              child: Container(
                width: pillWidth,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isFocused
                        ? CircaColors.clay
                        : (isToday
                            ? CircaColors.ink
                            : (isPredicted
                                ? CircaColors.clay.withValues(alpha: 0.35)
                                : CircaColors.line)),
                    width: isFocused ? 2.5 : (isToday ? 2.0 : 1.5),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      weekdayStr,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isFocused ? CircaColors.clay : CircaColors.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          "$dayNum",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: isFocused ? CircaColors.clay : CircaColors.ink,
                          ),
                        ),
                        if (isRecorded) ...[
                          const SizedBox(width: 3),
                          Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(
                              color: CircaColors.clay,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ] else if (isPredicted) ...[
                          const SizedBox(width: 3),
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: CircaColors.clay, width: 1.2),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Snaps horizontal date strip scrolls so each day pill centers cleanly in the viewport.
class DateStripSnapPhysics extends BouncingScrollPhysics {
  final double itemExtent;
  final double pillHalfWidth;

  const DateStripSnapPhysics({
    super.parent,
    this.itemExtent = HorizontalDateStrip.itemExtent,
    this.pillHalfWidth = 26.0,
  });

  @override
  DateStripSnapPhysics applyTo(ScrollPhysics? ancestor) {
    return DateStripSnapPhysics(
      parent: buildParent(ancestor),
      itemExtent: itemExtent,
      pillHalfWidth: pillHalfWidth,
    );
  }

  double _getTargetPixels(ScrollMetrics position, Tolerance tolerance, double velocity) {
    final snapBase = -(position.viewportDimension / 2) + pillHalfWidth;
    double page = (position.pixels - snapBase) / itemExtent;

    if (velocity.abs() >= tolerance.velocity) {
      final sim = super.createBallisticSimulation(position, velocity);
      if (sim != null) {
        page = (sim.x(2.0) - snapBase) / itemExtent;
      } else {
        page += velocity > 0 ? 0.5 : -0.5;
      }
    }

    return (snapBase + page.roundToDouble() * itemExtent)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
  }

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if ((velocity <= 0.0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0.0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final Tolerance tolerance = toleranceFor(position);
    final double target = _getTargetPixels(position, tolerance, velocity);
    if (target != position.pixels) {
      return ScrollSpringSimulation(
        spring,
        position.pixels,
        target,
        velocity,
        tolerance: tolerance,
      );
    }
    return null;
  }

  @override
  bool get allowImplicitScrolling => false;
}
