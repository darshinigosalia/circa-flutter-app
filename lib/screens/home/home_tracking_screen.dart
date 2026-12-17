import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../services/storage_service.dart';
import '../../models/onboarding_data.dart';
import '../../models/day_log.dart';
import '../common/components.dart';
import '../track/track_hub_screen.dart';
import '../track/symptoms_sub_screen.dart';
import '../charts/charts_screen.dart';
import '../common/circa_drawer.dart';
import '../track/med_track_screen.dart';
import '../settings/settings_screen.dart';
import '../../utils/cycle_math.dart';
import '../../utils/route_resolver.dart';
import 'package:circa_app/utils/app_clock.dart';

class ScheduleItem {
  final String id;
  final bool isMedication;
  final String name;
  final String timeText;
  final bool hasReminder;
  final DateTime date;

  ScheduleItem({
    required this.id,
    required this.isMedication,
    required this.name,
    required this.timeText,
    required this.hasReminder,
    required this.date,
  });
}

class HomeTrackingScreen extends StatefulWidget {
  final StorageService storage;

  const HomeTrackingScreen({super.key, required this.storage});

  @override
  State<HomeTrackingScreen> createState() => _HomeTrackingScreenState();
}

class _HomeTrackingScreenState extends State<HomeTrackingScreen> with RouteAware {
  bool _dismissedOnboardingBack = false;
  late DateTime _focusedDate;

  @override
  void initState() {
    super.initState();
    final now = AppClock.now();
    _focusedDate = DateTime(now.year, now.month, now.day);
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
    super.dispose();
  }

  @override
  void didPushNext() {
    // Only show the onboarding Back/dismiss row on the initial arrival after onboarding.
    if (!_dismissedOnboardingBack) {
      setState(() => _dismissedOnboardingBack = true);
    }
  }

  void _shiftFocusedDay(int delta) {
    setState(() {
      _focusedDate = CycleMath.addDays(_focusedDate, delta);
    });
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.storage,
      builder: (context, _) {
        final profile = widget.storage.profile;
        if (profile == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));

        final now = AppClock.now();
        final today = DateTime(now.year, now.month, now.day);
        final focusedDate = _focusedDate;
        final isToday = focusedDate.isAtSameMomentAs(today);
        
        int? dayOf;
        int? nextInDays;
        double logoAngle = 0;

        final isPeriPostmenopause =
            widget.storage.getSetting('periPostmenopause', defaultValue: false) == true;
        final isPausePeriodTracking =
            widget.storage.getSetting('pausePeriodTracking', defaultValue: false) == true;

        if (profile.anchor != null) {
          final anchorDateStr = profile.anchor!['date'];
          if (anchorDateStr != null) {
            final anchorDate = DateTime.parse(anchorDateStr);
            final interval = profile.anchor!['interval'] as int;

            final status = CycleMath.getAnchorStatus(anchorDate, interval, focusedDate);
            dayOf = status.dayInInterval;
            nextInDays = status.daysUntilNext;

            if (!isPeriPostmenopause && !isPausePeriodTracking) {
              logoAngle = ((dayOf - 1) / interval) * 360;
            }
          }
        }

        const hiddenForNonBleeding = {
          'bleeding',
          'bleeding flow',
          'lochia (bleeding)',
          'feeding',
        };
        final List<String> displaySymptoms = profile.symptomsToTrack
            .where((s) => !hiddenForNonBleeding.contains(s.trim().toLowerCase()))
            .take(6)
            .toList();

        // --- Schedule Logic ---
        final allMeds = widget.storage.getAllMedications();
        final allAppts = widget.storage.getAllAppointments();

        final todayItems = <ScheduleItem>[];
        final upcomingItems = <ScheduleItem>[];

        // Appointments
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

        // Medications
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
              // Sibling of everyday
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
              id: med.id, isMedication: true, name: med.name, 
              timeText: timesStr, hasReminder: med.isReminderEnabled, date: focusedDate
            ));
          }
          if (nextOccurrence != null) {
            upcomingItems.add(ScheduleItem(
              id: med.id, isMedication: true, name: med.name, 
              timeText: timesStr, hasReminder: med.isReminderEnabled, date: nextOccurrence
            ));
          }
        }

        upcomingItems.sort((a, b) => a.date.compareTo(b.date));
        final nextFiveUpcoming = upcomingItems.take(5).toList();

        return PopScope(
          canPop: !_dismissedOnboardingBack,
          child: Scaffold(
          backgroundColor: CircaColors.bg,
          drawer: CircaDrawer(storage: widget.storage, activeRoute: 'Home'),
          appBar: _buildAppBar(logoAngle),
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (Navigator.of(context).canPop() && !_dismissedOnboardingBack) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            InkWell(
                              onTap: () => Navigator.of(context).pop(),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.arrow_back, size: 16, color: CircaColors.muted),
                                    const SizedBox(width: 6),
                                    Text(
                                      "Back",
                                      style: CircaColors.helpText.copyWith(fontSize: 14, color: CircaColors.muted),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, size: 16, color: CircaColors.muted),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              tooltip: "Dismiss",
                              onPressed: () => setState(() => _dismissedOnboardingBack = true),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      // Header with centered date and prev/next day arrows
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left, color: CircaColors.accentDeep),
                            tooltip: 'Previous day',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                            onPressed: () => _shiftFocusedDay(-1),
                          ),
                          Expanded(
                            child: Text(
                              DateFormat("EEEE, MMMM d").format(focusedDate).toUpperCase(),
                              textAlign: TextAlign.center,
                              style: CircaColors.eyebrow.copyWith(color: CircaColors.accentDeep),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right, color: CircaColors.accentDeep),
                            tooltip: 'Next day',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                            onPressed: () => _shiftFocusedDay(1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isToday
                            ? "How are you feeling today?"
                            : (focusedDate.isBefore(today)
                                ? "How were you feeling?"
                                : "How are you feeling?"),
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 26, color: CircaColors.ink),
                      ),
                      const SizedBox(height: 32),

                      if (profile.anchor != null && dayOf != null) ...[
                        Text("YOUR ANCHOR", style: CircaColors.eyebrow),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: CircaColors.accentSoft,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: CircaColors.accentDeep, width: 1.5),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(profile.anchor!['type'] ?? 'Anchor', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                                    const SizedBox(height: 2),
                                    Text("every ${profile.anchor!['interval']} days", style: CircaColors.helpText.copyWith(fontSize: 14)),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text("Day $dayOf", style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                                  const SizedBox(height: 2),
                                  Text("next in ${nextInDays}d", style: CircaColors.helpText.copyWith(fontSize: 14)),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (profile.anchor!['isDefaultInterval'] == true) ...[
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => SettingsScreen(storage: widget.storage),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                "Using the default interval — you can change this anytime in Settings.",
                                style: CircaColors.helpText.copyWith(fontSize: 13, color: CircaColors.muted),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 32),
                      ],

                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text("QUICK LOG", style: CircaColors.eyebrow),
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
                        style: CircaColors.eyebrow,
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
                      Text("UPCOMING", style: CircaColors.eyebrow),
                      const SizedBox(height: 12),
                      if (nextFiveUpcoming.isEmpty)
                        GestureDetector(
                          onTap: () {
                            Navigator.of(context).push(MaterialPageRoute(builder: (_) => MedTrackScreen(storage: widget.storage)));
                          },
                          child: _buildEmptyState("Nothing scheduled yet. Add a medication or appointment.", isActionable: true),
                        )
                      else
                        ...nextFiveUpcoming.map((item) => _buildScheduleRow(item, showDate: true)),
                      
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
        ),
        );
      }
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
            color: CircaColors.accentDeep,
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
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: CircaColors.accentDeep),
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
        color: CircaColors.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isActionable ? CircaColors.accent : CircaColors.line, width: 1.5),
      ),
      child: Text(
        text,
        style: CircaColors.helpText.copyWith(
          fontSize: 14, 
          color: isActionable ? CircaColors.accentDeep : CircaColors.muted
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

  List<Widget> _buildLoggedTodaySection(DateTime focusedDate, DateTime today, profile) {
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
        style: CircaColors.eyebrow,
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

  Widget _buildQuickLogPenButton(DateTime date, profile) {
    return IconButton(
      icon: const Icon(Icons.edit_outlined, size: 18, color: CircaColors.accentDeep),
      tooltip: 'Log symptoms',
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onPressed: () {
        setState(() => _dismissedOnboardingBack = true);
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

  Widget _buildQuickLogChip(String label, DateTime date, profile) {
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
          setState(() => _dismissedOnboardingBack = true);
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
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: CircaColors.ink,
          ),
        ),
      ),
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
      title: CircaHeaderLockup(
        title: "circa",
        logoSize: 20,
        angle: angle,
        logoColor: CircaColors.brandSage,
        textStyle: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.19,
          color: CircaColors.brandSage,
        ),
      ),
      actions: const [
        SizedBox(width: 48),
      ],
    );
  }
}
