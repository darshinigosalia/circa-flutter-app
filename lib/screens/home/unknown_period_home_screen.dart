import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../services/storage_service.dart';
import '../../models/onboarding_data.dart';
import '../../models/day_log.dart';
import '../../models/user_profile.dart';
import '../common/components.dart';
import '../common/circa_drawer.dart';
import '../common/horizontal_date_strip.dart';
import '../track/track_hub_screen.dart';
import '../track/symptoms_sub_screen.dart';
import '../track/med_track_screen.dart';
import '../charts/charts_screen.dart';
import '../../utils/cycle_math.dart';
import '../../utils/route_resolver.dart';
import 'home_tracking_screen.dart';
import 'package:circa_app/utils/app_clock.dart';

class UnknownPeriodHomeScreen extends StatefulWidget {
  final StorageService storage;

  const UnknownPeriodHomeScreen({super.key, required this.storage});

  @override
  State<UnknownPeriodHomeScreen> createState() => _UnknownPeriodHomeScreenState();
}

class _UnknownPeriodHomeScreenState extends State<UnknownPeriodHomeScreen> {
  static const int _virtualCenterIndex = HorizontalDateStrip.defaultVirtualCenterIndex;
  static const int _virtualTotalDays = HorizontalDateStrip.defaultVirtualTotalDays;
  static const List<String> _defaultQuickLogSymptoms = [
    'Cramps',
    'Fatigue',
    'Headaches',
    'Bloating',
    'Mood changes',
    'Breast tenderness',
  ];

  late DateTime _anchorDate;
  late DateTime _focusedDate;
  late DateTime _displayMonth;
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
    const itemWidth = HorizontalDateStrip.itemExtent;
    final viewportWidth = MediaQuery.of(context).size.width;
    final centerOffset = _dateStripScrollController.offset + (viewportWidth / 2);
    final centerIndex = (centerOffset / itemWidth).floor();
    final offsetDays = centerIndex - _virtualCenterIndex;
    final visibleDate = DateTime(_anchorDate.year, _anchorDate.month, _anchorDate.day + offsetDays);

    final todayOffset = _virtualCenterIndex * itemWidth;
    final scrollOffset = _dateStripScrollController.offset;
    final isTodayInView =
        (todayOffset + HorizontalDateStrip.pillWidth >= scrollOffset) &&
        (todayOffset <= scrollOffset + viewportWidth);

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
    const itemWidth = HorizontalDateStrip.itemExtent;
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

  String _normalizeTime(String raw) {
    try {
      if (raw.toLowerCase().contains('a') || raw.toLowerCase().contains('p')) {
        return raw;
      }
      final parts = raw.split(':');
      if (parts.length == 2) {
        final h = int.parse(parts[0]);
        final m = int.parse(parts[1]);
        final ampm = h >= 12 ? 'PM' : 'AM';
        final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
        final mStr = m.toString().padLeft(2, '0');
        return "$h12:$mStr $ampm";
      }
    } catch (_) {}
    return raw;
  }

  Future<void> _confirmAndLogPeriodStart(UserProfile profile) async {
    DateTime selectedDate = _focusedDate;
    final now = AppClock.now();
    final today = DateTime(now.year, now.month, now.day);

    final confirmedDate = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: CircaColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final isSelectedToday = selectedDate.isAtSameMomentAs(today);
            final formattedDate = isSelectedToday
                ? "Today, ${DateFormat.MMMd().format(selectedDate)}"
                : DateFormat.yMMMMd().format(selectedDate);

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(26, 24, 26, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("PERIOD STARTED", style: CircaColors.eyebrow.copyWith(color: CircaColors.brandSage)),
                    const SizedBox(height: 8),
                    Text(
                      "Set Day 1 of your cycle",
                      style: CircaColors.title.copyWith(fontSize: 22),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      "We'll begin tracking your cycle from this date.",
                      style: CircaColors.helpText,
                    ),
                    const SizedBox(height: 20),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDate.isAfter(today) ? today : selectedDate,
                          firstDate: DateTime(today.year - 2),
                          lastDate: today,
                        );
                        if (picked != null) {
                          setSheetState(() {
                            selectedDate = DateTime(picked.year, picked.month, picked.day);
                          });
                        }
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: CircaColors.warmCream,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: CircaColors.line, width: 1.5),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  "START DATE",
                                  style: CircaColors.eyebrow.copyWith(
                                    color: CircaColors.muted,
                                    fontSize: 10,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  formattedDate,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: CircaColors.ink,
                                  ),
                                ),
                              ],
                            ),
                            const Text(
                              "Change",
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: CircaColors.brandSage,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    CircaButton(
                      label: "Confirm",
                      onPressed: () => Navigator.of(sheetContext).pop(selectedDate),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmedDate == null || !mounted) return;

    final startDate = CycleMath.normalizeDate(confirmedDate);
    final existing = widget.storage.getLogForDate(startDate);
    final updatedLog = (existing != null)
        ? existing.copyWith(
            loggedAt: AppClock.now(),
            periodStarted: true,
            bleedingFlowLevel: existing.bleedingFlowLevel ?? 'Medium',
          )
        : DayLog(
            date: startDate,
            loggedAt: AppClock.now(),
            periodStarted: true,
            bleedingFlowLevel: 'Medium',
          );

    await widget.storage.saveLog(updatedLog);

    final latestProfile = widget.storage.profile ?? profile;
    if (latestProfile.hasUnknownLastPeriod || latestProfile.lastPeriod == null) {
      await widget.storage.saveProfile(
        latestProfile.copyWith(
          lastPeriod: latestProfile.lastPeriod ?? startDate,
          hasUnknownLastPeriod: false,
        ),
      );
    }

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => resolveHome(widget.storage.profile, widget.storage),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.storage,
      builder: (context, _) {
        final profile = widget.storage.profile;
        if (profile == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        final now = AppClock.now();
        final today = DateTime(now.year, now.month, now.day);
        final focusedDate = _focusedDate;
        final isToday = focusedDate.isAtSameMomentAs(today);
        final allLogs = widget.storage.getAllLogs();

        final displaySymptoms = (profile.symptomsToTrack.isNotEmpty
                ? profile.symptomsToTrack
                : _defaultQuickLogSymptoms)
            .take(6)
            .toList();

        // --- Schedule Logic ---
        final allMeds = widget.storage.getAllMedications();
        final allAppts = widget.storage.getAllAppointments();

        final todayItems = <ScheduleItem>[];
        final upcomingItems = <ScheduleItem>[];

        for (var appt in allAppts) {
          final baseTimeStr = appt.time != null ? _normalizeTime(appt.time!) : 'No time';
          final displayTimeStr = appt.isRecurring
              ? '$baseTimeStr · ${appt.repeatLabel}'
              : baseTimeStr;
          final occurrences = appt.upcomingOccurrences(fromDate: focusedDate, limit: 5);

          for (final occ in occurrences) {
            if (occ.isAtSameMomentAs(focusedDate)) {
              todayItems.add(ScheduleItem(
                id: appt.id,
                isMedication: false,
                name: appt.name,
                timeText: displayTimeStr,
                hasReminder: appt.isReminderEnabled,
                date: occ,
              ));
            } else if (occ.isAfter(focusedDate)) {
              upcomingItems.add(ScheduleItem(
                id: appt.id,
                isMedication: false,
                name: appt.name,
                timeText: displayTimeStr,
                hasReminder: appt.isReminderEnabled,
                date: occ,
              ));
            }
          }
        }

        for (var med in allMeds) {
          if (med.frequency == 'as_needed') continue;

          final baseTimes = med.times.isEmpty
              ? 'No time'
              : med.times.map(_normalizeTime).join(', ');
          final reminderSuffix = (med.isReminderEnabled &&
                  med.reminderMode == 'minutesBefore' &&
                  med.reminderMinutesBefore > 0 &&
                  med.times.isNotEmpty)
              ? ' (${med.reminderMinutesBefore}m before)'
              : '';
          final dosagePrefix = med.dosage.trim().isNotEmpty
              ? '${med.dosage.trim()} · '
              : '';
          final timesStr = '$dosagePrefix$baseTimes$reminderSuffix';

          bool isDueToday = false;
          DateTime? nextOccurrence;

          if (med.frequency == 'everyday') {
            isDueToday = true;
            nextOccurrence = focusedDate.add(const Duration(days: 1));
          } else if (med.frequency == 'specific_days' || med.frequency == 'every_week') {
            if (med.specificDays.isEmpty) {
              isDueToday = true;
              nextOccurrence = focusedDate.add(const Duration(days: 1));
            } else {
              isDueToday = med.specificDays.contains(focusedDate.weekday);

              int minDays = 7;
              for (int d in med.specificDays) {
                int diff = d - focusedDate.weekday;
                if (diff <= 0) diff += 7;
                if (diff < minDays) minDays = diff;
              }
              nextOccurrence = focusedDate.add(Duration(days: minDays));
            }
          }

          if (isDueToday) {
            todayItems.add(ScheduleItem(
              id: med.id,
              isMedication: true,
              name: med.name,
              timeText: timesStr,
              hasReminder: med.isReminderEnabled,
              date: focusedDate,
            ));
          }
          if (nextOccurrence != null) {
            upcomingItems.add(ScheduleItem(
              id: med.id,
              isMedication: true,
              name: med.name,
              timeText: timesStr,
              hasReminder: med.isReminderEnabled,
              date: nextOccurrence,
            ));
          }
        }

        upcomingItems.sort((a, b) => a.date.compareTo(b.date));
        final nextFiveUpcoming = upcomingItems.take(5).toList();

        return Scaffold(
          backgroundColor: CircaColors.warmCream,
          drawer: CircaDrawer(storage: widget.storage, activeRoute: 'Home'),
          appBar: _buildAppBar(),
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top scrolling calendar strip
                      Builder(
                        builder: (context) {
                          final earliest = _focusedDate.isBefore(today) ? _focusedDate : today;
                          final latest = _focusedDate.isAfter(today) ? _focusedDate : today;
                          final displayMin = _displayMonth.isBefore(earliest) ? _displayMonth : earliest;
                          final displayMax = _displayMonth.isAfter(latest) ? _displayMonth : latest;
                          final timelineShading = CycleMath.buildTimelineShading(
                            allLogs: allLogs,
                            fallbackLastPeriod: null,
                            cycleLengthInDays: profile.cycleLengthInDays,
                            periodLengthInDays: profile.periodLengthInDays,
                            today: today,
                            rangeStart: CycleMath.addDays(displayMin, -365),
                            rangeEnd: CycleMath.addDays(displayMax, 365),
                            showFertility: false,
                          );
                          return CalendarStripSection(
                            controller: _dateStripScrollController,
                            anchorDate: _anchorDate,
                            selectedDate: _focusedDate,
                            today: today,
                            displayMonth: _displayMonth,
                            showBackToToday: !_isTodayInView || !_focusedDate.isAtSameMomentAs(today),
                            onBackToToday: _resetToToday,
                            timelineShading: timelineShading,
                            virtualCenterIndex: _virtualCenterIndex,
                            virtualTotalDays: _virtualTotalDays,
                            onDateSelected: (date) {
                              setState(() {
                                _focusedDate = date;
                                _displayMonth = DateTime(date.year, date.month, 1);
                              });
                              _scrollToFocusedDate(animate: true);
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 24),

                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 26),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isToday
                                  ? "How are you feeling today?"
                                  : (focusedDate.isBefore(today)
                                      ? "How were you feeling?"
                                      : "How are you feeling?"),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 26,
                                color: CircaColors.ink,
                              ),
                            ),
                            const SizedBox(height: 24),

                            // Period started card (replaces YOUR ANCHOR)
                            _buildPeriodStartedCard(profile, focusedDate, isToday),
                            const SizedBox(height: 32),

                            // QUICK LOG
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  "QUICK LOG",
                                  style: CircaColors.eyebrow.copyWith(color: CircaColors.brandSage),
                                ),
                                _buildQuickLogPenButton(focusedDate, profile),
                              ],
                            ),
                            if (displaySymptoms.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 12,
                                children: displaySymptoms
                                    .map((s) => _buildQuickLogChip(s, focusedDate, profile))
                                    .toList(),
                              ),
                            ],
                            const SizedBox(height: 32),

                            ..._buildLoggedTodaySection(focusedDate, today, profile),

                            // TODAY SECTION
                            Text(
                              isToday
                                  ? "TODAY"
                                  : DateFormat("EEE, MMM d").format(focusedDate).toUpperCase(),
                              style: CircaColors.eyebrow.copyWith(color: CircaColors.brandSage),
                            ),
                            const SizedBox(height: 12),
                            if (todayItems.isEmpty)
                              _buildEmptyState(
                                isToday ? "Nothing scheduled today." : "Nothing scheduled for this day.",
                              )
                            else
                              ...todayItems.map((item) => _buildScheduleRow(item)),

                            const SizedBox(height: 32),

                            // UPCOMING SECTION
                            Text(
                              "UPCOMING",
                              style: CircaColors.eyebrow.copyWith(color: CircaColors.brandSage),
                            ),
                            const SizedBox(height: 12),
                            if (nextFiveUpcoming.isEmpty)
                              GestureDetector(
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(builder: (_) => MedTrackScreen(storage: widget.storage)),
                                  );
                                },
                                child: _buildEmptyState(
                                  "Nothing scheduled yet. Add a medication or appointment.",
                                  isActionable: true,
                                ),
                              )
                            else
                              ...nextFiveUpcoming.map((item) => _buildScheduleRow(item, showDate: true)),

                            const SizedBox(height: 32),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom Action Bar
              Container(
                decoration: const BoxDecoration(
                  color: CircaColors.warmCream,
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
                          label: "Track",
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => TrackHubScreen(
                                  date: focusedDate,
                                  storage: widget.storage,
                                  data: OnboardingData(
                                    cycleType: profile.cycleType,
                                    isPregnant: profile.isPregnant,
                                    lastPeriod: profile.lastPeriod,
                                    showFertility: profile.showFertility,
                                  ),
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

  Widget _buildPeriodStartedCard(UserProfile profile, DateTime focusedDate, bool isToday) {
    final dateHint = isToday
        ? "Tap whenever bleeding begins to set today as Day 1."
        : "Tap to set ${DateFormat.MMMd().format(focusedDate)} as Day 1.";

    return Material(
      color: CircaColors.accentSoft,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => _confirmAndLogPeriodStart(profile),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: CircaColors.brandSage, width: 1.5),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Period started",
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                  color: CircaColors.brandSage,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                dateHint,
                style: CircaColors.helpText.copyWith(fontSize: 14, color: CircaColors.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScheduleRow(ScheduleItem item, {bool showDate = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CircaColors.line, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(
            item.isMedication ? Icons.medication_liquid : Icons.event,
            color: CircaColors.brandSage,
            size: 24,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: CircaColors.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  showDate
                      ? "${DateFormat("MMM d").format(item.date)} • ${item.timeText}"
                      : item.timeText,
                  style: const TextStyle(color: CircaColors.muted, fontSize: 14),
                ),
              ],
            ),
          ),
          if (item.hasReminder)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: CircaColors.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                "Reminder",
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: CircaColors.brandSage),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String text, {bool isActionable = false}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isActionable ? CircaColors.brandSage : CircaColors.line, width: 1.5),
      ),
      child: Text(
        text,
        style: CircaColors.helpText.copyWith(
          fontSize: 14,
          color: isActionable ? CircaColors.brandSage : CircaColors.muted,
        ),
      ),
    );
  }

  List<String> _getLoggedSymptomChips(DayLog? log) {
    if (log == null) return [];
    final chips = <String>[];

    if (log.bleedingFlowLevel != null) {
      chips.add(log.bleedingFlowColour != null
          ? "Bleeding: ${log.bleedingFlowLevel} (${log.bleedingFlowColour})"
          : "Bleeding: ${log.bleedingFlowLevel}");
    }

    if (log.dischargeAmount != null) {
      chips.add(log.dischargeColour != null
          ? "Discharge: ${log.dischargeAmount} (${log.dischargeColour})"
          : "Discharge: ${log.dischargeAmount}");
    }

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
      } else if (name == 'Headaches' &&
          (val.isEmpty ||
              val.toLowerCase() == 'mild' ||
              val.toLowerCase() == 'moderate' ||
              val.toLowerCase() == 'severe')) {
        chips.add(val.isNotEmpty ? "$name: $val" : "Headache");
      } else if (val.isNotEmpty) {
        chips.add('$name: $val');
      } else {
        chips.add(name);
      }
    }

    for (final cs in log.customSymptoms) {
      chips.add(cs.detail.isNotEmpty ? "${cs.name}: ${cs.detail}" : cs.name);
    }

    return chips;
  }

  List<Widget> _buildLoggedTodaySection(DateTime focusedDate, DateTime today, UserProfile profile) {
    final todayLog = widget.storage.getLogForDate(focusedDate);
    final chips = _getLoggedSymptomChips(todayLog);
    final notes = todayLog?.notes.trim() ?? '';
    if (chips.isEmpty && notes.isEmpty) return const [];
    final isToday = focusedDate.isAtSameMomentAs(today);

    void openTrack() {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TrackHubScreen(
            date: focusedDate,
            storage: widget.storage,
            data: OnboardingData(
              cycleType: profile.cycleType,
              isPregnant: profile.isPregnant,
              lastPeriod: profile.lastPeriod,
              showFertility: profile.showFertility,
            ),
          ),
        ),
      );
    }

    return [
      Text(
        isToday
            ? "LOGGED TODAY"
            : "LOGGED ON ${DateFormat("MMM d").format(focusedDate).toUpperCase()}",
        style: CircaColors.eyebrow.copyWith(color: CircaColors.brandSage),
      ),
      const SizedBox(height: 12),
      GestureDetector(
        onTap: openTrack,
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
                  Expanded(
                    child: Text(
                      chips.isNotEmpty
                          ? "${chips.length} ${chips.length == 1 ? 'SYMPTOM' : 'SYMPTOMS'} LOGGED"
                          : "NOTES",
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: CircaColors.muted,
                      ),
                    ),
                  ),
                  const Icon(Icons.edit_outlined, size: 18, color: CircaColors.muted),
                ],
              ),
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 12),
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
              if (notes.isNotEmpty) ...[
                if (chips.isNotEmpty) const SizedBox(height: 14),
                if (chips.isNotEmpty)
                  const Text(
                    "Notes",
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: CircaColors.muted,
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  notes,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w400,
                    color: CircaColors.ink,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 32),
    ];
  }

  Widget _buildQuickLogPenButton(DateTime date, UserProfile profile) {
    return IconButton(
      icon: const Icon(Icons.edit_outlined, size: 18, color: CircaColors.brandSage),
      tooltip: 'Log symptoms',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onPressed: () {
        final data = OnboardingData(
          cycleType: profile.cycleType,
          isPregnant: profile.isPregnant,
          lastPeriod: profile.lastPeriod,
          showFertility: profile.showFertility,
        );
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => TrackHubScreen(
              date: date,
              storage: widget.storage,
              data: data,
            ),
          ),
        );
      },
    );
  }

  Widget _buildQuickLogChip(String label, DateTime date, UserProfile profile) {
    return GestureDetector(
      onTap: () async {
        final existing = widget.storage.getLogForDate(date);
        final draft = existing?.copyWith() ?? DayLog(date: date, loggedAt: AppClock.now());

        final updatedDraft = await Navigator.of(context).push<DayLog>(
          MaterialPageRoute(
            builder: (_) => SymptomsSubScreen(
              draft: draft,
              preSelected: label,
              storage: widget.storage,
            ),
          ),
        );

        if (updatedDraft != null && mounted) {
          final data = OnboardingData(
            cycleType: profile.cycleType,
            isPregnant: profile.isPregnant,
            lastPeriod: profile.lastPeriod,
            showFertility: profile.showFertility,
          );
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TrackHubScreen(
                date: date,
                storage: widget.storage,
                data: data,
                initialDraft: updatedDraft,
              ),
            ),
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: CircaColors.paper,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: CircaColors.line, width: 1.5),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: CircaColors.ink,
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: CircaColors.warmCream,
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
        child: CircaHeaderLockup(
          title: "circa",
          logoSize: 20,
          angle: 0.0,
          logoColor: CircaColors.brandSage,
          textStyle: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.19,
            color: CircaColors.brandSage,
          ),
        ),
      ),
      actions: const [
        SizedBox(width: 48),
      ],
    );
  }
}
