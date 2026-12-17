import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';

/// A clean, collapsible monthly calendar for the simplified non-bleeding,
/// non-pregnant Track flow.
class TrackMonthCalendar extends StatefulWidget {
  final DateTime visibleMonth;
  final DateTime selectedDate;
  final DateTime today;
  final Set<DateTime> loggedDates;
  final ValueChanged<DateTime> onDateSelected;
  final ValueChanged<int> onMonthChanged;
  final VoidCallback? onTodayPressed;

  const TrackMonthCalendar({
    super.key,
    required this.visibleMonth,
    required this.selectedDate,
    required this.today,
    required this.loggedDates,
    required this.onDateSelected,
    required this.onMonthChanged,
    this.onTodayPressed,
  });

  @override
  State<TrackMonthCalendar> createState() => _TrackMonthCalendarState();
}

class _TrackMonthCalendarState extends State<TrackMonthCalendar> {
  bool _isCollapsed = false;

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isSameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  List<DateTime?> _buildCollapsedWeek() {
    final anchor = _isSameMonth(widget.selectedDate, widget.visibleMonth)
        ? widget.selectedDate
        : DateTime(widget.visibleMonth.year, widget.visibleMonth.month, 1);
    final sundayOffset = anchor.weekday % 7;
    final weekStart = DateTime(anchor.year, anchor.month, anchor.day - sundayOffset);
    return List<DateTime?>.generate(7, (i) {
      return DateTime(weekStart.year, weekStart.month, weekStart.day + i);
    });
  }

  @override
  Widget build(BuildContext context) {
    final daysInMonth =
        DateTime(widget.visibleMonth.year, widget.visibleMonth.month + 1, 0).day;
    final firstWeekday =
        DateTime(widget.visibleMonth.year, widget.visibleMonth.month, 1).weekday;
    final startOffset = firstWeekday == 7 ? 0 : firstWeekday;
    final showTodayChip = widget.onTodayPressed != null &&
        (!_isSameMonth(widget.visibleMonth, widget.today) ||
            !_isSameDay(widget.selectedDate, widget.today));

    return Container(
      decoration: const BoxDecoration(
        color: CircaColors.paper,
        border: Border(
          bottom: BorderSide(color: CircaColors.line, width: 1.5),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Month header + collapse toggle + month navigation
          Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _isCollapsed = !_isCollapsed),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        DateFormat.yMMMM().format(widget.visibleMonth),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: CircaColors.ink,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _isCollapsed
                            ? Icons.keyboard_arrow_down
                            : Icons.keyboard_arrow_up,
                        size: 20,
                        color: CircaColors.muted,
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              if (showTodayChip)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: CircaColors.accentSoft,
                      foregroundColor: CircaColors.brandSage,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: widget.onTodayPressed,
                    child: const Text(
                      'Today',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              IconButton(
                icon: const Icon(Icons.chevron_left, color: CircaColors.ink),
                tooltip: 'Previous month',
                visualDensity: VisualDensity.compact,
                onPressed: () => widget.onMonthChanged(-1),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right, color: CircaColors.ink),
                tooltip: 'Next month',
                visualDensity: VisualDensity.compact,
                onPressed: () => widget.onMonthChanged(1),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Weekday header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: const ['S', 'M', 'T', 'W', 'T', 'F', 'S'].map((d) {
              return SizedBox(
                width: 36,
                child: Center(
                  child: Text(
                    d,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: CircaColors.muted,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),

          // Swipeable calendar grid (monthly or collapsed week)
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity;
              if (velocity == null || velocity.abs() < 150) return;
              if (velocity < 0) {
                widget.onMonthChanged(1);
              } else {
                widget.onMonthChanged(-1);
              }
            },
            child: AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: _isCollapsed
                  ? _buildWeekRow(_buildCollapsedWeek())
                  : _buildMonthGrid(startOffset, daysInMonth),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekRow(List<DateTime?> dates) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: dates.map((date) {
        if (date == null) return const SizedBox(width: 40, height: 40);
        final inVisibleMonth = _isSameMonth(date, widget.visibleMonth);
        return SizedBox(
          width: 40,
          height: 40,
          child: _buildDayCell(date, isDimmed: !inVisibleMonth),
        );
      }).toList(),
    );
  }

  Widget _buildMonthGrid(int startOffset, int daysInMonth) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        mainAxisSpacing: 4,
        crossAxisSpacing: 0,
        mainAxisExtent: 40,
      ),
      itemCount: startOffset + daysInMonth,
      itemBuilder: (context, index) {
        if (index < startOffset) return const SizedBox.shrink();
        final day = index - startOffset + 1;
        final date = DateTime(widget.visibleMonth.year, widget.visibleMonth.month, day);
        return _buildDayCell(date);
      },
    );
  }

  Widget _buildDayCell(DateTime date, {bool isDimmed = false}) {
    final isSelected = _isSameDay(date, widget.selectedDate);
    final isToday = _isSameDay(date, widget.today);
    final hasLog = widget.loggedDates.contains(date);

    Color textColor;
    if (isSelected) {
      textColor = Colors.white;
    } else if (isToday) {
      textColor = CircaColors.brandSage;
    } else if (isDimmed) {
      textColor = CircaColors.muted.withValues(alpha: 0.65);
    } else {
      textColor = CircaColors.ink;
    }

    return GestureDetector(
      onTap: () => widget.onDateSelected(date),
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isSelected ? CircaColors.brandSage : Colors.transparent,
            border: isToday
                ? Border.all(
                    color: CircaColors.brandSage,
                    width: 1.5,
                  )
                : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight:
                      (isSelected || isToday) ? FontWeight.w700 : FontWeight.w500,
                  color: textColor,
                ),
              ),
              if (hasLog)
                Positioned(
                  bottom: 3,
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? Colors.white : CircaColors.clay,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
