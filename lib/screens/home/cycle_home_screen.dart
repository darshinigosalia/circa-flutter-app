import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../models/onboarding_data.dart';
import '../../models/day_log.dart';
import '../../services/storage_service.dart';
import '../../utils/cycle_math.dart';
import '../../utils/cycle_extractor.dart';
import '../../utils/route_resolver.dart';
import '../../utils/constants.dart';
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

class _CycleHomeScreenState extends State<CycleHomeScreen> with RouteAware, SingleTickerProviderStateMixin {
  static const int _virtualCenterIndex = 100000;
  static const int _virtualTotalDays = 200000;

  DateTime _anchorDate = DateTime(AppClock.now().year, AppClock.now().month, AppClock.now().day);
  DateTime _focusedDate = DateTime(AppClock.now().year, AppClock.now().month, AppClock.now().day);
  DateTime _displayMonth = DateTime(AppClock.now().year, AppClock.now().month, 1);
  bool _isTodayInView = true;
  final ScrollController _dateStripScrollController = ScrollController();
  final GlobalKey _symptomsSectionKey = GlobalKey();

  late AnimationController _hintAnimController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _arrowBobAnimation;
  bool _showHint = false;

  @override
  void initState() {
    super.initState();
    final now = AppClock.now();
    _anchorDate = DateTime(now.year, now.month, now.day);
    _focusedDate = _anchorDate;
    _displayMonth = DateTime(now.year, now.month, 1);
    _isTodayInView = true;
    _dateStripScrollController.addListener(_onScroll);

    _hintAnimController = AnimationController(
      vsync: this,
      duration: AppConstants.symptomsHintDuration,
    );

    _fadeAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.0).chain(CurveTween(curve: Curves.easeOut)),
        weight: 10,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 75,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.0).chain(CurveTween(curve: Curves.easeIn)),
        weight: 15,
      ),
    ]).animate(_hintAnimController);

    _slideAnimation = TweenSequence<Offset>([
      TweenSequenceItem(
        tween: Tween<Offset>(begin: const Offset(0, 0.5), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 10,
      ),
      TweenSequenceItem(
        tween: ConstantTween<Offset>(Offset.zero),
        weight: 90,
      ),
    ]).animate(_hintAnimController);

    _arrowBobAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: ConstantTween<double>(0.0), weight: 10),
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 4.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 10),
      TweenSequenceItem(tween: Tween<double>(begin: 4.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 10),
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 4.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 10),
      TweenSequenceItem(tween: Tween<double>(begin: 4.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 10),
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 4.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 10),
      TweenSequenceItem(tween: Tween<double>(begin: 4.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 10),
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 4.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 10),
      TweenSequenceItem(tween: Tween<double>(begin: 4.0, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 10),
      TweenSequenceItem(tween: ConstantTween<double>(0.0), weight: 10),
    ]).animate(_hintAnimController);

    _hintAnimController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        if (mounted) {
          setState(() {
            _showHint = false;
          });
        }
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToFocusedDate(animate: false);
      _checkSymptomsVisibilityAndTrigger();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final modalRoute = ModalRoute.of(context);
    if (modalRoute != null) {
      appRouteObserver.subscribe(this, modalRoute);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    _hintAnimController.dispose();
    _dateStripScrollController.removeListener(_onScroll);
    _dateStripScrollController.dispose();
    super.dispose();
  }

  @override
  void didPopNext() {
    _checkSymptomsVisibilityAndTrigger();
  }

  @override
  void didPush() {
    _checkSymptomsVisibilityAndTrigger();
  }

  void _checkSymptomsVisibilityAndTrigger() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final targetContext = _symptomsSectionKey.currentContext;
      if (targetContext == null) return;

      final renderBox = targetContext.findRenderObject() as RenderBox?;
      if (renderBox == null || !renderBox.hasSize) return;

      final position = renderBox.localToGlobal(Offset.zero);
      final size = renderBox.size;
      final mediaQuery = MediaQuery.of(context);
      final screenHeight = mediaQuery.size.height;
      final topBoundary = mediaQuery.padding.top;
      final bottomBoundary = screenHeight - mediaQuery.padding.bottom;

      final bool is100PercentVisible = position.dy >= topBoundary && (position.dy + size.height) <= bottomBoundary;

      if (!is100PercentVisible) {
        _triggerHintAnimation();
      }
    });
  }

  void _triggerHintAnimation() {
    if (!mounted) return;
    setState(() {
      _showHint = true;
    });
    _hintAnimController.forward(from: 0.0);
  }

  void _onScroll() {
    if (!_dateStripScrollController.hasClients) return;
    const itemWidth = 60.0;
    final viewportWidth = MediaQuery.of(context).size.width;
    final centerOffset = _dateStripScrollController.offset + (viewportWidth / 2);
    final centerIndex = (centerOffset / itemWidth).floor();
    final offsetDays = centerIndex - _virtualCenterIndex;
    final visibleDate = DateTime(_anchorDate.year, _anchorDate.month, _anchorDate.day + offsetDays);

    final todayOffset = _virtualCenterIndex * itemWidth;
    final scrollOffset = _dateStripScrollController.offset;
    final isTodayInView = (todayOffset + 52.0 >= scrollOffset) && (todayOffset <= scrollOffset + viewportWidth);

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
    final viewportWidth = MediaQuery.of(context).size.width;
    final targetOffset = (targetIndex * itemWidth) - (viewportWidth / 2) + 26.0;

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
    if (mounted) {
      if (result == true) {
        setState(() {});
      }
      _checkSymptomsVisibilityAndTrigger();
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
        final today = CycleMath.normalizeDate(now);
        final allLogs = widget.storage.getAllLogs();
        final profile = widget.storage.profile;
        final cycleLengthInDays = allLogs.isNotEmpty
            ? CycleExtractor.calculatePredictedCycleLength(
                allLogs,
                fallbackCycleLength: profile?.cycleLengthInDays ?? 28,
              )
            : (profile?.cycleLengthInDays ?? 28);
        final periodLengthInDays = allLogs.isNotEmpty
            ? CycleExtractor.calculatePredictedPeriodLength(
                allLogs,
                fallbackPeriodLength: profile?.periodLengthInDays ?? widget.data.periodLengthInDays ?? 4,
              )
            : (profile?.periodLengthInDays ?? widget.data.periodLengthInDays ?? 4);

        final activeCycleStart = CycleMath.getActiveCycleStart(
          _focusedDate,
          allLogs,
          fallbackLastPeriod: lmp,
        );
        final int? dayInCycle = activeCycleStart != null
            ? CycleMath.getDayInCycle(activeCycleStart, _focusedDate, cycleLengthInDays)
            : null;
        final isRecordedPeriod = CycleMath.isRecordedPeriodDay(_focusedDate, allLogs);
        final hasShorterPeriodEnded = activeCycleStart != null
            ? CycleMath.hasShorterPeriodEndedForCycle(activeCycleStart, _focusedDate, allLogs)
            : false;
        final showFertility = widget.storage.isFertilityVisible;
        final PhaseInfo? phase = dayInCycle != null
            ? CycleMath.getPhase(
                dayInCycle,
                cycleLengthInDays,
                periodLengthInDays,
                isRecordedPeriodDay: isRecordedPeriod,
                hasShorterPeriodEnded: hasShorterPeriodEnded,
                showFertility: showFertility,
              )
            : (isRecordedPeriod
                ? PhaseInfo("Menstrual", "Your period; rest and be gentle with yourself.")
                : null);

        // --- Calculate Upcoming Metrics ---
        // Project Next Period and Fertile Days forward from activeCycleStart (or lmp if before any logged start).
        final metricsStart = activeCycleStart ?? lmp;
        // 1. Next Period (relative to _focusedDate, never auto-advancing past overdue dates)
        final nextPeriod = CycleMath.getNextPeriod(metricsStart, _focusedDate, cycleLengthInDays);
        final variabilityDays = CycleExtractor.calculateCycleVariabilityDays(allLogs);
        final nextPeriodDates = DateFormat("MMM d").format(nextPeriod);
        final nextPeriodCountdown = CycleMath.formatPeriodCountdown(_focusedDate, nextPeriod);

        // 2. Next / Active Fertile Window
        // Show the current cycle's fertile window (with "Active now") while _focusedDate
        // is inside [ovulationDay - 3, ovulationDay + 1]. Only project the next cycle's
        // fertile window after ovulationDay + 1 has passed.
        final ovDayOffset = CycleMath.getOvulationDay(cycleLengthInDays) - 1;
        DateTime fertileStartFor(DateTime cycleStart) =>
            CycleMath.addDays(cycleStart, ovDayOffset - 3);
        DateTime fertileEndFor(DateTime cycleStart) =>
            CycleMath.addDays(cycleStart, ovDayOffset + 1);

        final currentFertileStart = fertileStartFor(metricsStart);
        final currentFertileEnd = fertileEndFor(metricsStart);
        final isInActiveFertileWindow =
            !_focusedDate.isBefore(currentFertileStart) &&
            !_focusedDate.isAfter(currentFertileEnd);
        final hasCurrentWindowPassed = _focusedDate.isAfter(currentFertileEnd);

        final nextCycleStart = hasCurrentWindowPassed ? nextPeriod : metricsStart;
        final nextFertileStart = fertileStartFor(nextCycleStart);
        final nextFertileEnd = fertileEndFor(nextCycleStart);
        final nextFertileDates = nextFertileStart.month == nextFertileEnd.month
            ? "${DateFormat("MMM d").format(nextFertileStart)}–${DateFormat("d").format(nextFertileEnd)}"
            : "${DateFormat("MMM d").format(nextFertileStart)}–${DateFormat("MMM d").format(nextFertileEnd)}";
        final daysToNextFertile = CycleMath.daysBetween(_focusedDate, nextFertileStart);
        final String nextFertileSubtitle;
        if (isInActiveFertileWindow) {
          nextFertileSubtitle = "Active now";
        } else if (daysToNextFertile > 0) {
          nextFertileSubtitle = daysToNextFertile == 1 ? "in 1 day" : "in $daysToNextFertile days";
        } else if (daysToNextFertile == 0) {
          nextFertileSubtitle = "Starts today";
        } else {
          nextFertileSubtitle = "±$variabilityDays day range";
        }

        final completedCycles =
            CycleExtractor.extractCycles(allLogs).where((c) => c.length != null).toList();
        final isPeriPostmenopause =
            widget.storage.getSetting('periPostmenopause', defaultValue: false) == true;
        final isPausePeriodTracking =
            widget.storage.getSetting('pausePeriodTracking', defaultValue: false) == true;
        final double logoAngle = (isPeriPostmenopause || isPausePeriodTracking || dayInCycle == null)
            ? 0.0
            : ((dayInCycle - 1) / cycleLengthInDays) * 360;
        final String predictionsNote;
        if (isPeriPostmenopause) {
          predictionsNote =
              "Cycle predictions are paused as your body transitions. Keep logging daily symptoms and any bleeding to understand your shifting rhythm.";
        } else if (isPausePeriodTracking) {
          predictionsNote =
              "Cycle predictions are on pause. You can still log daily symptoms and notes to honor your rhythm and understand how you feel.";
        } else if (completedCycles.length < 3) {
          predictionsNote =
              "Predictions adapt as you log. Once we have 3 cycles recorded, predictions will refine to your median cycle length.";
        } else {
          predictionsNote =
              "Predictions adapt as you log. Currently based on your median cycle length from your recent cycles.";
        }

        return Scaffold(
          backgroundColor: CircaColors.bg,
          drawer: CircaDrawer(storage: widget.storage, activeRoute: 'Home'),
          appBar: _buildAppBar(logoAngle),
          body: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: SafeArea(
                  top: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Horizontal Date Slider (Top Section)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 26),
                        child: Row(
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
                      ),
                      const SizedBox(height: 10),
                      Builder(
                        builder: (context) {
                          final earliest = _focusedDate.isBefore(today) ? _focusedDate : today;
                          final latest = _focusedDate.isAfter(today) ? _focusedDate : today;
                          final displayMin = _displayMonth.isBefore(earliest) ? _displayMonth : earliest;
                          final displayMax = _displayMonth.isAfter(latest) ? _displayMonth : latest;
                          final timelineShading = CycleMath.buildTimelineShading(
                            allLogs: allLogs,
                            fallbackLastPeriod: lmp,
                            cycleLengthInDays: cycleLengthInDays,
                            periodLengthInDays: periodLengthInDays,
                            today: today,
                            rangeStart: CycleMath.addDays(displayMin, -365),
                            rangeEnd: CycleMath.addDays(displayMax, 365),
                            showFertility: showFertility && !isPeriPostmenopause && !isPausePeriodTracking,
                          );
                          return _buildHorizontalDateSlider(timelineShading, today);
                        },
                      ),
                      const SizedBox(height: 24),

                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 26),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Header: Phase Information
                      Text(
                        dayInCycle != null ? "CYCLE DAY $dayInCycle" : "CYCLE HISTORY",
                        style: CircaColors.eyebrow,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        phase != null ? "${phase.name} phase" : "No period logged",
                        style: CircaColors.title.copyWith(fontSize: 30),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        phase?.note ?? "Log a period start to see cycle day and phase details for this date.",
                        style: CircaColors.helpText,
                      ),
                      const SizedBox(height: 24),

                      // Upcoming Metrics
                      if (!isPeriPostmenopause && !isPausePeriodTracking) ...[
                        Text("CYCLE METRICS", style: CircaColors.eyebrow),
                        const SizedBox(height: 12),
                        Builder(
                          builder: (context) {
                            final showFertility = widget.storage.isFertilityVisible;
                            const cardSpacing = 10.0;

                            Widget buildMetricCard(
                              String title,
                              String value,
                              String subtitle,
                            ) {
                              return Expanded(
                                child: CircaCard(
                                  title: title,
                                  value: value,
                                  subtitle: subtitle,
                                ),
                              );
                            }

                            return IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  buildMetricCard(
                                    "Next Period",
                                    nextPeriodDates,
                                    nextPeriodCountdown,
                                  ),
                                  if (showFertility) ...[
                                    const SizedBox(width: cardSpacing),
                                    buildMetricCard(
                                      "Fertile Days",
                                      nextFertileDates,
                                      nextFertileSubtitle,
                                    ),
                                  ],
                                  const SizedBox(width: cardSpacing),
                                  buildMetricCard(
                                    "Cycle Length",
                                    "$cycleLengthInDays days",
                                    "$periodLengthInDays day period",
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Refinement Note
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: CircaColors.paper,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: CircaColors.line, width: 1.5),
                        ),
                        child: Text(
                          predictionsNote,
                          style: CircaColors.helpText.copyWith(fontSize: 13),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // SYMPTOMS Section
                      _buildSymptomsSection(),
                      const SizedBox(height: 24),

                      // NOTES Section
                      _buildNotesSection(),
                      const SizedBox(height: 32),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_showHint)
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 24,
                  child: IgnorePointer(
                    child: Center(
                      child: SlideTransition(
                        position: _slideAnimation,
                        child: FadeTransition(
                          opacity: _fadeAnimation,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                            decoration: BoxDecoration(
                              color: CircaColors.ink,
                              borderRadius: BorderRadius.circular(100),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.18),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  "You can track symptoms below",
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                AnimatedBuilder(
                                  animation: _arrowBobAnimation,
                                  builder: (context, child) {
                                    return Transform.translate(
                                      offset: Offset(0, _arrowBobAnimation.value),
                                      child: child,
                                    );
                                  },
                                  child: const Icon(
                                    Icons.arrow_downward_rounded,
                                    size: 16,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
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
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircaLogo(size: 20, angle: angle, color: CircaColors.brandSage),
            const SizedBox(width: 8),
            const Text(
              "circa",
              textHeightBehavior: TextHeightBehavior(
                applyHeightToFirstAscent: false,
                applyHeightToLastDescent: false,
              ),
              style: TextStyle(
                fontSize: 19,
                height: 1.1,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.19,
                color: CircaColors.brandSage,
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

  Widget _buildHorizontalDateSlider(
    CycleTimelineShading timelineShading,
    DateTime today,
  ) {
    return SizedBox(
      height: 66,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: ListView.builder(
          controller: _dateStripScrollController,
          scrollDirection: Axis.horizontal,
          physics: const _DateStripSnapPhysics(),
          itemCount: _virtualTotalDays,
          itemExtent: 60.0,
        itemBuilder: (context, index) {
          final offsetDays = index - _virtualCenterIndex;
          final date = CycleMath.addDays(_anchorDate, offsetDays);
          final isFocused = date.year == _focusedDate.year &&
              date.month == _focusedDate.month &&
              date.day == _focusedDate.day;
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
                color: bgColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isFocused
                      ? CircaColors.clay
                      : (isToday
                          ? CircaColors.ink
                          : (isPredicted ? CircaColors.clay.withValues(alpha: 0.35) : CircaColors.line)),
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

  int _countSymptoms(DayLog? log) {
    if (log == null) return 0;
    int count = 0;
    if (log.bleedingFlowLevel != null) count++;
    if (log.dischargeAmount != null) count++;
    count += log.symptoms.length;
    count += log.customSymptoms.length;
    return count;
  }

  List<String> _getLoggedSymptomChips(DayLog? log) {
    if (log == null) return [];
    final chips = <String>[];
    
    // Bleeding Flow
    if (log.bleedingFlowLevel != null) {
      chips.add(log.bleedingFlowColour != null 
          ? "Bleeding: ${log.bleedingFlowLevel} (${log.bleedingFlowColour})" 
          : "Bleeding: ${log.bleedingFlowLevel}");
    }
    
    // Discharge
    if (log.dischargeAmount != null) {
      chips.add(log.dischargeColour != null
          ? "Discharge: ${log.dischargeAmount} (${log.dischargeColour})"
          : "Discharge: ${log.dischargeAmount}");
    }
    
    // Standard Symptoms
    for (final entry in log.symptoms.entries) {
      final name = entry.key;
      final val = entry.value;
      
      if (name == 'Mood changes') {
        if (val == 'Low') {
          chips.add('Low mood');
        } else if (val == 'Positive') {
          chips.add('Positive mood');
        } else if (val.isNotEmpty) {
          chips.add('$val mood');
        } else {
          chips.add('Mood changes');
        }
      } else if (name == 'Headaches' && (val.isEmpty || val.toLowerCase() == 'mild' || val.toLowerCase() == 'moderate' || val.toLowerCase() == 'severe')) {
        chips.add(val.isNotEmpty ? "$name: $val" : "Headache");
      } else if (val.isNotEmpty) {
        chips.add('$name: $val');
      } else {
        chips.add(name);
      }
    }
    
    // Custom Symptoms
    for (final cs in log.customSymptoms) {
      chips.add(cs.detail.isNotEmpty ? "${cs.name}: ${cs.detail}" : cs.name);
    }
    
    return chips;
  }

  void _openSymptomsTracker() async {
    final existing = widget.storage.getLogForDate(_focusedDate);
    final draft = existing?.copyWith() ?? DayLog(date: _focusedDate, loggedAt: AppClock.now());

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SymptomsSubScreen(
          draft: draft,
        ),
      ),
    );
    if (mounted) {
      _checkSymptomsVisibilityAndTrigger();
    }
  }

  Future<void> _openNotesEditor() async {
    final existing = widget.storage.getLogForDate(_focusedDate);
    final savedText = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: CircaColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (_) => _NotesEditorSheet(initialText: existing?.notes ?? ''),
    );

    if (savedText != null && mounted) {
      final baseLog = existing ?? DayLog(date: _focusedDate, loggedAt: AppClock.now());
      final updated = baseLog.copyWith(
        notes: savedText,
        loggedAt: AppClock.now(),
      );
      await widget.storage.saveLog(updated);
    }
  }

  Widget _buildNotesSection() {
    final log = widget.storage.getLogForDate(_focusedDate);
    final hasIud = log?.contraceptionType == 'IUD';
    final notes = log?.notes ?? '';
    final hasNotes = notes.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("NOTES", style: CircaColors.eyebrow),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: _openNotesEditor,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: hasIud ? CircaColors.apricot : CircaColors.paper,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: hasIud ? CircaColors.clay : CircaColors.line,
                width: 1.5,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasIud)
                        const Text(
                          "IUD added",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: CircaColors.clay,
                          ),
                        ),
                      if (hasIud && hasNotes) const SizedBox(height: 6),
                      if (hasNotes)
                        Text(
                          notes,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            color: CircaColors.ink,
                            height: 1.4,
                          ),
                        )
                      else if (!hasIud)
                        const Text(
                          "No notes added",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w400,
                            color: CircaColors.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  hasNotes ? Icons.edit_outlined : Icons.add,
                  size: 18,
                  color: hasIud ? CircaColors.clay : CircaColors.muted,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSymptomsSection() {
    final log = widget.storage.getLogForDate(_focusedDate);
    final count = _countSymptoms(log);
    final chips = _getLoggedSymptomChips(log);

    return KeyedSubtree(
      key: _symptomsSectionKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("SYMPTOMS", style: CircaColors.eyebrow),
          const SizedBox(height: 12),
          if (chips.isNotEmpty)
            _buildLoggedSymptomsCard(count, chips)
          else
            _buildEmptySymptomsCard(),
        ],
      ),
    );
  }

  Widget _buildLoggedSymptomsCard(int count, List<String> chips) {
    return GestureDetector(
      onTap: _openSymptomsTracker,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: CircaColors.paper,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: CircaColors.line, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: CircaColors.accentSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: CircaColors.accentDeep,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "$count ${count == 1 ? 'SYMPTOM' : 'SYMPTOMS'} LOGGED",
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: CircaColors.muted,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 18, color: CircaColors.muted),
                  onPressed: _openSymptomsTracker,
                  splashRadius: 20,
                  constraints: const BoxConstraints(),
                  padding: EdgeInsets.zero,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: chips.map((chipText) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: CircaColors.apricot,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    chipText,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: CircaColors.clay,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptySymptomsCard() {
    return GestureDetector(
      onTap: _openSymptomsTracker,
      child: CustomPaint(
        painter: DashedRRectPainter(
          color: CircaColors.line,
          strokeWidth: 1.5,
          dash: 5.0,
          gap: 4.0,
          radius: 16.0,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: CircaColors.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.spa_outlined,
                      size: 20,
                      color: CircaColors.accentDeep,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      "NOTHING LOGGED YET",
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: CircaColors.muted,
                      ),
                    ),
                  ),
                  const Icon(Icons.add, size: 20, color: CircaColors.muted),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                "Tap to note how today felt — energy, mood, cramps, anything.",
                style: CircaColors.helpText.copyWith(
                  fontSize: 14,
                  color: CircaColors.muted,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DashedRRectPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double gap;
  final double dash;
  final double radius;

  DashedRRectPainter({
    this.color = CircaColors.line,
    this.strokeWidth = 1.5,
    this.dash = 5.0,
    this.gap = 4.0,
    this.radius = 16.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(strokeWidth / 2, strokeWidth / 2, size.width - strokeWidth, size.height - strokeWidth),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    final pathMetrics = path.computeMetrics();
    for (final metric in pathMetrics) {
      double distance = 0.0;
      while (distance < metric.length) {
        final double nextDistance = distance + dash;
        canvas.drawPath(
          metric.extractPath(distance, nextDistance.clamp(0.0, metric.length)),
          paint,
        );
        distance = nextDistance + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedRRectPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.dash != dash ||
        oldDelegate.gap != gap ||
        oldDelegate.radius != radius;
  }
}

class _NotesEditorSheet extends StatefulWidget {
  final String initialText;

  const _NotesEditorSheet({required this.initialText});

  @override
  State<_NotesEditorSheet> createState() => _NotesEditorSheetState();
}

class _NotesEditorSheetState extends State<_NotesEditorSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        top: 24,
        left: 24,
        right: 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("NOTES", style: CircaColors.eyebrow),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 4,
            minLines: 3,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16, color: CircaColors.ink),
            decoration: InputDecoration(
              hintText: "Anything you'd like to remember about today...",
              hintStyle: const TextStyle(color: CircaColors.muted),
              filled: true,
              fillColor: CircaColors.paper,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CircaColors.line, width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CircaColors.clay, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 16),
          CircaButton(
            label: "Save",
            onPressed: () {
              Navigator.pop(context, _controller.text.trim());
            },
          ),
        ],
      ),
    );
  }
}

/// Snaps horizontal date strip scrolls so each day pill centers cleanly in the viewport.
class _DateStripSnapPhysics extends BouncingScrollPhysics {
  final double itemExtent;
  final double pillHalfWidth;

  const _DateStripSnapPhysics({
    super.parent,
    this.itemExtent = 60.0,
    this.pillHalfWidth = 26.0,
  });

  @override
  _DateStripSnapPhysics applyTo(ScrollPhysics? ancestor) {
    return _DateStripSnapPhysics(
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
