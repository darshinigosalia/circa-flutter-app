import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../models/onboarding_data.dart';
import '../../models/day_log.dart';
import '../../services/storage_service.dart';
import '../../utils/cycle_math.dart';
import '../../utils/cycle_extractor.dart';
import '../common/components.dart';
import '../track/symptoms_sub_screen.dart';
import '../charts/charts_screen.dart';
import '../common/circa_drawer.dart';
import 'period_calendar_bottom_sheet.dart';
import 'package:circa_app/utils/app_clock.dart';

class CycleHomeScreen extends StatefulWidget {
  final OnboardingData data;
  final StorageService storage;

  const CycleHomeScreen({
    super.key,
    required this.data,
    required this.storage,
  });

  @override
  State<CycleHomeScreen> createState() => _CycleHomeScreenState();
}

class _CycleHomeScreenState extends State<CycleHomeScreen> {
  static const int _virtualCenterIndex = 100000;
  static const int _virtualTotalDays = 200000;

  DateTime _anchorDate = DateTime(AppClock.now().year, AppClock.now().month, AppClock.now().day);
  DateTime _focusedDate = DateTime(AppClock.now().year, AppClock.now().month, AppClock.now().day);
  DateTime _displayMonth = DateTime(AppClock.now().year, AppClock.now().month, 1);
  bool _isTodayInView = true;
  final ScrollController _dateStripScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final now = AppClock.now();
    _anchorDate = DateTime(now.year, now.month, now.day);
    _focusedDate = _anchorDate;
    _displayMonth = DateTime(now.year, now.month, 1);
    _isTodayInView = true;
    _dateStripScrollController.addListener(_onScroll);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToFocusedDate(animate: false);
    });
  }

  @override
  void dispose() {
    _dateStripScrollController.removeListener(_onScroll);
    _dateStripScrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_dateStripScrollController.hasClients) return;
    const itemWidth = 60.0;
    final screenWidth = MediaQuery.of(context).size.width - 52.0;
    final centerOffset = _dateStripScrollController.offset + (screenWidth / 2);
    final centerIndex = (centerOffset / itemWidth).floor();
    final offsetDays = centerIndex - _virtualCenterIndex;
    final visibleDate = DateTime(_anchorDate.year, _anchorDate.month, _anchorDate.day + offsetDays);

    final todayOffset = _virtualCenterIndex * itemWidth;
    final scrollOffset = _dateStripScrollController.offset;
    final isTodayInView = (todayOffset + 52.0 >= scrollOffset) && (todayOffset <= scrollOffset + screenWidth);

    final monthChanged = visibleDate.month != _displayMonth.month || visibleDate.year != _displayMonth.year;
    final viewChanged = isTodayInView != _isTodayInView;

    if (monthChanged || viewChanged) {
      setState(() {
        if (monthChanged) _displayMonth = DateTime(visibleDate.year, visibleDate.month, 1);
        if (viewChanged) _isTodayInView = isTodayInView;
      });
    }
  }

  void _scrollToFocusedDate({bool animate = true}) {
    if (!_dateStripScrollController.hasClients) return;
    final daysDiff = CycleMath.daysBetween(_anchorDate, _focusedDate);
    final targetIndex = _virtualCenterIndex + daysDiff;
    const itemWidth = 60.0;
    final screenWidth = MediaQuery.of(context).size.width - 52.0;
    final targetOffset = (targetIndex * itemWidth) - (screenWidth / 2) + 26.0;

    if (animate) {
      _dateStripScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      _dateStripScrollController.jumpTo(targetOffset);
    }
  }

  void _resetToToday() {
    final now = AppClock.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      _focusedDate = today;
      _displayMonth = DateTime(today.year, today.month, 1);
      _isTodayInView = true;
    });
    _scrollToFocusedDate(animate: true);
  }

  void _openPeriodCalendar() async {
    final result = await PeriodCalendarBottomSheet.show(
      context,
      storage: widget.storage,
      initialFocusedDate: _focusedDate,
    );
    if (result == true && mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.storage,
      builder: (context, _) {
        final lmp = widget.storage.mostRecentPeriodStart ?? widget.storage.profile?.lastPeriod ?? widget.data.lastPeriod;
        if (lmp == null) {
          return const Scaffold(body: Center(child: Text("No cycle data found.")));
        }

        final now = AppClock.now();
        final today = DateTime(now.year, now.month, now.day);
        final cycleLengthInDays = widget.storage.profile?.cycleLengthInDays ?? 28;
        final periodLengthInDays = widget.storage.profile?.periodLengthInDays ?? widget.data.periodLengthInDays ?? 4;

        final dayInCycle = CycleMath.getDayInCycle(lmp, _focusedDate, cycleLengthInDays);
        final phase = CycleMath.getPhase(dayInCycle, cycleLengthInDays, periodLengthInDays);
        final allLogs = widget.storage.getAllLogs();

        // --- Calculate 4 Metrics ---
        // 1. Last Period
        final cycles = CycleExtractor.extractCycles(allLogs);
        String lastPeriodDates;
        String lastPeriodDuration;

        if (cycles.isNotEmpty) {
          final lastCycle = cycles.first;
          final s = lastCycle.startDate;
          final e = lastCycle.periodEndDate;
          if (e != null) {
            lastPeriodDates = "${DateFormat("MMM d").format(s)} – ${DateFormat("MMM d").format(e)}";
            final days = lastCycle.periodLength ?? (CycleMath.daysBetween(s, e) + 1);
            lastPeriodDuration = "$days days";
          } else {
            lastPeriodDates = DateFormat("MMM d").format(s);
            final bleedingDays = lastCycle.bleedingDays > 0 ? lastCycle.bleedingDays : periodLengthInDays;
            lastPeriodDuration = "$bleedingDays days";
          }
        } else {
          lastPeriodDates = DateFormat("MMM d").format(lmp);
          lastPeriodDuration = "$periodLengthInDays days";
        }

        // 2. Next Period
        final nextPeriod = CycleMath.getNextPeriod(lmp, today, cycleLengthInDays);
        final nextPeriodDates = "~${DateFormat("MMM d").format(nextPeriod)}";
        final daysToNextPeriod = CycleMath.daysBetween(today, nextPeriod);
        final nextPeriodCountdown = daysToNextPeriod == 0 ? "Today" : "in $daysToNextPeriod days";

        // 3. Last Fertile Window
        final ovDayOffset = CycleMath.getOvulationDay(cycleLengthInDays) - 1;
        final lastOvDate = lmp.add(Duration(days: ovDayOffset));
        final lastFertileStart = lastOvDate.subtract(const Duration(days: 3));
        final lastFertileEnd = lastOvDate.add(const Duration(days: 1));
        final lastFertileDates = "${DateFormat("MMM d").format(lastFertileStart)} – ${DateFormat("MMM d").format(lastFertileEnd)}";
        final lastFertileSubtitle = "$cycleLengthInDays day avg";

        // 4. Next Fertile Window
        final nextOvDate = nextPeriod.add(Duration(days: ovDayOffset));
        final nextFertileStart = nextOvDate.subtract(const Duration(days: 3));
        final nextFertileEnd = nextOvDate.add(const Duration(days: 1));
        final nextFertileDates = "~${DateFormat("MMM d").format(nextFertileStart)} – ${DateFormat("MMM d").format(nextFertileEnd)}";
        final daysToNextFertile = CycleMath.daysBetween(today, nextFertileStart);
        final nextFertileSubtitle = daysToNextFertile > 0 ? "in $daysToNextFertile days" : "$cycleLengthInDays day avg";

        final logoAngle = ((dayInCycle - 1) / cycleLengthInDays) * 360;

        return Scaffold(
          backgroundColor: CircaColors.bg,
          drawer: CircaDrawer(storage: widget.storage, activeRoute: 'Home'),
          appBar: _buildAppBar(logoAngle),
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Horizontal Date Slider (Top Section)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            DateFormat.yMMMM().format(_displayMonth).toUpperCase(),
                            style: CircaColors.eyebrow.copyWith(fontSize: 12),
                          ),
                          if (!_isTodayInView || !_focusedDate.isAtSameMomentAs(today))
                            GestureDetector(
                              onTap: _resetToToday,
                              child: const Text(
                                "Back to Today",
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: CircaColors.clay,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildHorizontalDateSlider(allLogs, today),
                      const SizedBox(height: 24),

                      // Header: Phase Information
                      Text("CYCLE DAY $dayInCycle", style: CircaColors.eyebrow),
                      const SizedBox(height: 8),
                      Text("${phase.name} phase", style: CircaColors.title),
                      const SizedBox(height: 6),
                      Text(phase.note, style: CircaColors.helpText),
                      const SizedBox(height: 24),

                      // Focused Date Status Pill
                      _buildFocusedDayHeader(),
                      const SizedBox(height: 24),

                      // 2x2 Metrics Grid
                      Text("CYCLE METRICS", style: CircaColors.eyebrow),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: CircaCard(
                              title: "Last Period",
                              value: lastPeriodDates,
                              subtitle: lastPeriodDuration,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: CircaCard(
                              title: "Next Period",
                              value: nextPeriodDates,
                              subtitle: nextPeriodCountdown,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: CircaCard(
                              title: "Last Fertile Window",
                              value: lastFertileDates,
                              subtitle: lastFertileSubtitle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: CircaCard(
                              title: "Next Fertile Window",
                              value: nextFertileDates,
                              subtitle: nextFertileSubtitle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Refinement Note
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: CircaColors.paper,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: CircaColors.line, width: 1.5),
                        ),
                        child: Text(
                          "Predictions adapt as you log. Once we have 3 cycles recorded, predictions will refine to your median cycle length.",
                          style: CircaColors.helpText.copyWith(fontSize: 13),
                        ),
                      ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),

              // Bottom Action Bar
              Container(
                decoration: const BoxDecoration(
                  color: CircaColors.bg,
                  border: Border(top: BorderSide(color: CircaColors.line, width: 1.5)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: CircaButton(
                          label: "Track Symptoms",
                          onPressed: () async {
                            final existing = widget.storage.getLogForDate(_focusedDate);
                            final draft = existing?.copyWith() ?? DayLog(date: _focusedDate, loggedAt: AppClock.now());

                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => SymptomsSubScreen(
                                  draft: draft,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 1,
                        child: CircaButton(
                          label: "Charts",
                          isGhost: true,
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => ChartsScreen(storage: widget.storage)),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(double angle) {
    return AppBar(
      backgroundColor: CircaColors.bg,
      elevation: 0,
      centerTitle: true,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1.5),
        child: Container(color: CircaColors.line, height: 1.5),
      ),
      leading: Builder(
        builder: (context) => IconButton(
          icon: const Icon(Icons.menu, color: CircaColors.ink),
          onPressed: () => Scaffold.of(context).openDrawer(),
        ),
      ),
      title: GestureDetector(
        onTap: _resetToToday,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircaLogo(size: 17, angle: angle),
            const SizedBox(width: 8),
            const Text(
              "Today",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: CircaColors.ink,
              ),
            ),
          ],
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.calendar_month_outlined, color: CircaColors.ink),
          tooltip: "Log Period",
          onPressed: _openPeriodCalendar,
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildHorizontalDateSlider(List<DayLog> allLogs, DateTime today) {
    return SizedBox(
      height: 66,
      child: ListView.builder(
        controller: _dateStripScrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _virtualTotalDays,
        itemExtent: 60.0,
        itemBuilder: (context, index) {
          final offsetDays = index - _virtualCenterIndex;
          final date = DateTime(_anchorDate.year, _anchorDate.month, _anchorDate.day + offsetDays);
          final isFocused = date.year == _focusedDate.year &&
              date.month == _focusedDate.month &&
              date.day == _focusedDate.day;
          final isToday = date.year == today.year &&
              date.month == today.month &&
              date.day == today.day;
          final isRecorded = CycleMath.isRecordedPeriodDay(date, allLogs);
          final weekdayStr = DateFormat("E").format(date).substring(0, 3).toUpperCase();
          final dayNum = date.day;

          return GestureDetector(
            onTap: () {
              setState(() {
                _focusedDate = date;
                _displayMonth = DateTime(date.year, date.month, 1);
              });
              _scrollToFocusedDate(animate: true);
            },
            child: Container(
              width: 52,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: isFocused
                    ? CircaColors.clay
                    : (isRecorded ? CircaColors.clay.withValues(alpha: 0.12) : CircaColors.paper),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isFocused
                      ? CircaColors.clay
                      : (isToday ? CircaColors.ink : CircaColors.line),
                  width: isToday ? 2.0 : 1.5,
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
                      color: isFocused ? Colors.white70 : CircaColors.muted,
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
                          color: isFocused ? Colors.white : CircaColors.ink,
                        ),
                      ),
                      if (isRecorded && !isFocused) ...[
                        const SizedBox(width: 3),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: const BoxDecoration(
                            color: CircaColors.clay,
                            shape: BoxShape.circle,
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
    );
  }

  Widget _buildFocusedDayHeader() {
    final log = widget.storage.getLogForDate(_focusedDate);
    final isPeriodDay = log != null && (log.periodStarted || log.periodEnded || log.bleedingFlowLevel != null);
    final symptomsCount = log?.symptoms.length ?? 0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CircaColors.line, width: 1.5),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isPeriodDay ? CircaColors.apricot : CircaColors.accentSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isPeriodDay ? Icons.water_drop : Icons.calendar_today,
              color: isPeriodDay ? CircaColors.clay : CircaColors.accentDeep,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat("EEEE, MMMM d").format(_focusedDate),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: CircaColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isPeriodDay
                      ? "Period logged • $symptomsCount symptoms"
                      : (symptomsCount > 0 ? "$symptomsCount symptoms logged" : "No symptoms logged yet"),
                  style: CircaColors.helpText.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
