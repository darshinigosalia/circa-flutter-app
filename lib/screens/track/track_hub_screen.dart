import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../models/onboarding_data.dart';
import '../../models/cycle_type.dart';
import '../../models/pregnancy_outcome.dart';
import '../../utils/route_resolver.dart';
import '../../models/day_log.dart';
import '../../services/storage_service.dart';
import '../../utils/cycle_math.dart';
import '../../utils/cycle_extractor.dart';
import '../common/components.dart';
import '../common/horizontal_date_strip.dart';
import 'symptoms_sub_screen.dart';
import 'track_month_calendar.dart';
import 'package:circa_app/utils/app_clock.dart';

class TrackHubScreen extends StatefulWidget {
  final DateTime date;
  final StorageService storage;
  final OnboardingData data;
  final DayLog? initialDraft;

  const TrackHubScreen({
    super.key,
    required this.date,
    required this.storage,
    required this.data,
    this.initialDraft,
  });

  @override
  State<TrackHubScreen> createState() => _TrackHubScreenState();
}

class _TrackHubScreenState extends State<TrackHubScreen> {
  late DayLog _log;
  late DayLog _baselineLog;
  late DateTime _anchorDate;
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  bool _isTodayInView = true;
  late ScrollController _dateScrollController;
  late final TextEditingController _notesController;

  bool get _isNonBleedingNonPregnant {
    final profile = widget.storage.profile;
    return profile != null &&
        profile.cycleType == CycleType.noPeriods &&
        !profile.isPregnant &&
        profile.pregnancyOutcome != PregnancyOutcome.postpartum &&
        profile.pregnancyOutcome != PregnancyOutcome.recovery;
  }

  bool get _hasUnsavedChanges => !_logsHaveSameContent(_log, _baselineLog);

  bool _logsHaveSameContent(DayLog a, DayLog b) {
    if (a.bleedingFlowLevel != b.bleedingFlowLevel ||
        a.bleedingFlowColour != b.bleedingFlowColour ||
        a.dischargeAmount != b.dischargeAmount ||
        a.dischargeColour != b.dischargeColour ||
        a.notes != b.notes ||
        a.symptoms.length != b.symptoms.length ||
        a.customSymptoms.length != b.customSymptoms.length) {
      return false;
    }
    for (final entry in a.symptoms.entries) {
      if (b.symptoms[entry.key] != entry.value) return false;
    }
    for (int i = 0; i < a.customSymptoms.length; i++) {
      if (a.customSymptoms[i].name != b.customSymptoms[i].name ||
          a.customSymptoms[i].detail != b.customSymptoms[i].detail) {
        return false;
      }
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    final now = AppClock.now();
    _anchorDate = DateTime(now.year, now.month, now.day);
    _selectedDate = DateTime(widget.date.year, widget.date.month, widget.date.day);
    _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
    _isTodayInView = _selectedDate.isAtSameMomentAs(_anchorDate);
    _dateScrollController = ScrollController();
    _dateScrollController.addListener(_onDateStripScroll);

    final existing = widget.storage.getLogForDate(_selectedDate);
    _baselineLog = existing != null
        ? existing.copyWith()
        : DayLog(date: _selectedDate, loggedAt: AppClock.now());

    if (widget.initialDraft != null) {
      _log = widget.initialDraft!;
    } else {
      _log = _baselineLog.copyWith();
    }

    _notesController = TextEditingController(text: _log.notes);
    _notesController.addListener(_onNotesChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_isNonBleedingNonPregnant) {
        _scrollToSelectedDate(animate: false);
      }
    });
  }

  void _onNotesChanged() {
    if (_log.notes == _notesController.text) return;
    setState(() {
      _log = _log.copyWith(notes: _notesController.text);
    });
  }

  @override
  void dispose() {
    _notesController.removeListener(_onNotesChanged);
    _notesController.dispose();
    _dateScrollController.removeListener(_onDateStripScroll);
    _dateScrollController.dispose();
    super.dispose();
  }

  void _openCalendarPicker() async {
    final today = DateTime(AppClock.now().year, AppClock.now().month, AppClock.now().day);
    final initial = _selectedDate.isAfter(today) ? today : _selectedDate;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(today.year - 2, 1, 1),
      lastDate: today,
      selectableDayPredicate: (d) => !DateTime(d.year, d.month, d.day).isAfter(today),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: CircaColors.accent,
              onPrimary: Colors.white,
              surface: CircaColors.paper,
              onSurface: CircaColors.ink,
            ),
            dialogTheme: const DialogThemeData(backgroundColor: CircaColors.paper),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      final normPicked = DateTime(picked.year, picked.month, picked.day);
      if (normPicked.isAfter(today)) return;
      _selectDate(normPicked);
    }
  }

  void _selectDate(DateTime date) {
    final normDate = CycleMath.normalizeDate(date);
    final existing = widget.storage.getLogForDate(normDate);
    final loaded = existing != null
        ? existing.copyWith()
        : DayLog(date: normDate, loggedAt: AppClock.now());

    setState(() {
      _selectedDate = normDate;
      _visibleMonth = DateTime(normDate.year, normDate.month, 1);
      _baselineLog = loaded.copyWith();
      _log = loaded;
    });
    if (_notesController.text != loaded.notes) {
      _notesController.text = loaded.notes;
    }
    if (!_isNonBleedingNonPregnant) {
      _scrollToSelectedDate(animate: true);
    }
  }

  void _changeMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta, 1);
    });
  }

  Set<DateTime> _getLoggedDates() {
    final logs = widget.storage.getAllLogs();
    final result = <DateTime>{};
    for (final l in logs) {
      final hasData = l.bleedingFlowLevel != null ||
          l.dischargeAmount != null ||
          l.symptoms.isNotEmpty ||
          l.customSymptoms.isNotEmpty ||
          l.notes.trim().isNotEmpty;
      if (hasData) {
        result.add(CycleMath.normalizeDate(l.date));
      }
    }
    return result;
  }

  void _onDateStripScroll() {
    if (!_dateScrollController.hasClients) return;
    final viewportWidth = MediaQuery.of(context).size.width;
    final centerOffset = _dateScrollController.offset + (viewportWidth / 2);
    final centerIndex = (centerOffset / HorizontalDateStrip.itemExtent).floor();
    final offsetDays = centerIndex - HorizontalDateStrip.defaultVirtualCenterIndex;
    final visibleDate = CycleMath.addDays(_anchorDate, offsetDays);

    final todayOffset =
        HorizontalDateStrip.defaultVirtualCenterIndex * HorizontalDateStrip.itemExtent;
    final scrollOffset = _dateScrollController.offset;
    final isTodayInView =
        (todayOffset + HorizontalDateStrip.pillWidth >= scrollOffset) &&
        (todayOffset <= scrollOffset + viewportWidth);

    final monthChanged =
        visibleDate.month != _visibleMonth.month || visibleDate.year != _visibleMonth.year;
    final viewChanged = isTodayInView != _isTodayInView;

    if (monthChanged || viewChanged) {
      setState(() {
        if (monthChanged) _visibleMonth = DateTime(visibleDate.year, visibleDate.month, 1);
        if (viewChanged) _isTodayInView = isTodayInView;
      });
    }
  }

  void _scrollToSelectedDate({bool animate = true}) {
    if (!_dateScrollController.hasClients) return;
    final daysDiff = CycleMath.daysBetween(_anchorDate, _selectedDate);
    final targetIndex = HorizontalDateStrip.defaultVirtualCenterIndex + daysDiff;
    final viewportWidth = MediaQuery.of(context).size.width;
    final targetOffset =
        (targetIndex * HorizontalDateStrip.itemExtent) - (viewportWidth / 2) + 26.0;
    final clampedOffset = targetOffset.clamp(
      _dateScrollController.position.minScrollExtent,
      _dateScrollController.position.maxScrollExtent,
    );

    if (animate) {
      _dateScrollController.animateTo(
        clampedOffset,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      _dateScrollController.jumpTo(clampedOffset);
    }
  }

  CycleTimelineShading _buildTimelineShading(DateTime today) {
    final storedLogs = widget.storage.getAllLogs();
    final effectiveLogs = storedLogs
        .where((l) => !CycleMath.normalizeDate(l.date).isAtSameMomentAs(_selectedDate))
        .toList()
      ..add(_log);

    final profile = widget.storage.profile;
    final lmp = widget.storage.mostRecentPeriodStart ??
        profile?.lastPeriod ??
        widget.data.lastPeriod;
    final cycleLengthInDays = effectiveLogs.isNotEmpty
        ? CycleExtractor.calculatePredictedCycleLength(
            effectiveLogs,
            fallbackCycleLength: profile?.cycleLengthInDays ?? 28,
          )
        : (profile?.cycleLengthInDays ?? 28);
    final periodLengthInDays = effectiveLogs.isNotEmpty
        ? CycleExtractor.calculatePredictedPeriodLength(
            effectiveLogs,
            fallbackPeriodLength:
                profile?.periodLengthInDays ?? widget.data.periodLengthInDays ?? 4,
          )
        : (profile?.periodLengthInDays ?? widget.data.periodLengthInDays ?? 4);

    final isPeriPostmenopause =
        widget.storage.getSetting('periPostmenopause', defaultValue: false) == true;
    final isPausePeriodTracking =
        widget.storage.getSetting('pausePeriodTracking', defaultValue: false) == true;
    final showFertility =
        (profile?.showFertility ?? widget.data.showFertility ?? false) &&
            !isPeriPostmenopause &&
            !isPausePeriodTracking;

    final earliest = _selectedDate.isBefore(today) ? _selectedDate : today;
    final latest = _selectedDate.isAfter(today) ? _selectedDate : today;
    final displayMin = _visibleMonth.isBefore(earliest) ? _visibleMonth : earliest;
    final displayMax = _visibleMonth.isAfter(latest) ? _visibleMonth : latest;

    return CycleMath.buildTimelineShading(
      allLogs: effectiveLogs,
      fallbackLastPeriod: lmp,
      cycleLengthInDays: cycleLengthInDays,
      periodLengthInDays: periodLengthInDays,
      today: today,
      rangeStart: CycleMath.addDays(displayMin, -365),
      rangeEnd: CycleMath.addDays(displayMax, 365),
      showFertility: showFertility,
    );
  }

  Widget _buildHorizontalDateStrip(DateTime today) {
    final timelineShading = _buildTimelineShading(today);
    return CalendarStripSection(
      controller: _dateScrollController,
      anchorDate: _anchorDate,
      selectedDate: _selectedDate,
      today: today,
      displayMonth: _visibleMonth,
      showBackToToday: !_isTodayInView || !_selectedDate.isAtSameMomentAs(today),
      onBackToToday: () {
        setState(() {
          _isTodayInView = true;
        });
        _selectDate(today);
      },
      timelineShading: timelineShading,
      onDateSelected: (date) {
        if (date.year == _selectedDate.year &&
            date.month == _selectedDate.month &&
            date.day == _selectedDate.day) {
          return;
        }
        _selectDate(date);
      },
    );
  }

  void _saveLog() async {
    final toSave = _log.copyWith(
      loggedAt: AppClock.now(),
    );
    await widget.storage.saveLog(toSave);
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => resolveHome(widget.storage.profile, widget.storage)),
        (route) => false,
      );
    }
  }

  Future<void> _saveSimplifiedLog() async {
    FocusScope.of(context).unfocus();
    final toSave = _log.copyWith(
      notes: _notesController.text,
      loggedAt: AppClock.now(),
    );
    await widget.storage.saveLog(toSave);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Saved ✓", style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: CircaColors.ink,
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => resolveHome(widget.storage.profile, widget.storage)),
      (route) => false,
    );
  }

  int _countSymptoms() {
    int count = 0;
    if (_log.bleedingFlowLevel != null) count++;
    if (_log.dischargeAmount != null) count++;
    count += _log.symptoms.length;
    count += _log.customSymptoms.length;
    if (_log.notes.isNotEmpty) count++;
    return count;
  }

  int _countSymptomsOnly() {
    int count = 0;
    if (_log.bleedingFlowLevel != null) count++;
    if (_log.dischargeAmount != null) count++;
    count += _log.symptoms.length;
    count += _log.customSymptoms.length;
    return count;
  }

  void _openSymptoms() async {
    final updatedDraft = await Navigator.of(context).push<DayLog>(
      MaterialPageRoute(
        builder: (_) => SymptomsSubScreen(
          draft: _log,
          storage: widget.storage,
        ),
      ),
    );
    if (updatedDraft != null && mounted) {
      final stored = widget.storage.getLogForDate(_selectedDate);
      setState(() {
        _log = updatedDraft;
        if (_notesController.text != updatedDraft.notes) {
          _notesController.text = updatedDraft.notes;
        }
        if (stored != null && _logsHaveSameContent(stored, updatedDraft)) {
          _baselineLog = stored.copyWith();
        }
      });
    }
  }

  void _openIntercourseSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: CircaColors.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Log intercourse", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: CircaColors.ink)),
                const SizedBox(height: 24),
                _bottomSheetButton(
                  "With protection", 
                  () {
                    setState(() => _log = _log.copyWith(intercourseProtected: true));
                    Navigator.pop(context);
                  },
                  isSelected: _log.intercourseProtected == true,
                ),
                const SizedBox(height: 12),
                _bottomSheetButton(
                  "Without protection", 
                  () {
                    setState(() => _log = _log.copyWith(intercourseProtected: false));
                    Navigator.pop(context);
                  },
                  isSelected: _log.intercourseProtected == false,
                ),
                const SizedBox(height: 12),
                _bottomSheetButton(
                  "None", 
                  () {
                    setState(() => _log = _log.copyWith(intercourseProtected: null));
                    Navigator.pop(context);
                  }, 
                  isGhost: true,
                  isSelected: _log.intercourseProtected == null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openContraceptionSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: CircaColors.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      isScrollControlled: true,
      builder: (context) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Started contraception / IUD today", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: CircaColors.ink)),
                const SizedBox(height: 24),
                ...["Morning-after pill", "Monthly pill", "IUD", "Patch", "Implant"].map((opt) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _bottomSheetButton(
                      opt, 
                      () {
                        setState(() => _log = _log.copyWith(contraceptionType: opt));
                        Navigator.pop(context);
                      },
                      isSelected: _log.contraceptionType == opt,
                    ),
                  );
                }),
                _bottomSheetButton(
                  "None", 
                  () {
                    setState(() => _log = _log.copyWith(contraceptionType: null));
                    Navigator.pop(context);
                  }, 
                  isGhost: true,
                  isSelected: _log.contraceptionType == null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openBBTSheet() {
    final TextEditingController controller = TextEditingController(
      text: _log.basalBodyTemperature?.toString() ?? '',
    );
    showModalBottomSheet(
      context: context,
      backgroundColor: CircaColors.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      isScrollControlled: true,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
            top: 24, left: 26, right: 26,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Basal Body Temperature", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: CircaColors.ink)),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  hintText: "e.g., 98.2 or 36.6",
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
              ),
              const SizedBox(height: 24),
              _bottomSheetButton("Save", () {
                final val = double.tryParse(controller.text);
                setState(() => _log = _log.copyWith(basalBodyTemperature: val));
                Navigator.pop(context);
              }),
              const SizedBox(height: 12),
              _bottomSheetButton("Clear", () {
                setState(() => _log = _log.copyWith(basalBodyTemperature: null));
                Navigator.pop(context);
              }, isGhost: true),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }

  Widget _bottomSheetButton(String label, VoidCallback onTap, {bool isGhost = false, bool isSelected = false}) {
    return SizedBox(
      width: double.infinity,
      child: CircaButton(
        label: label,
        isGhost: isGhost,
        isSelected: isSelected,
        onPressed: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime(AppClock.now().year, AppClock.now().month, AppClock.now().day);
    final normDate = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    final isToday = normDate.isAtSameMomentAs(today);

    final title = isToday ? "What would you like to log?" : "Logging for ${DateFormat("E, MMM d").format(_selectedDate)}";
    final isSimplified = _isNonBleedingNonPregnant;
    final saveText = isSimplified
        ? "Save log"
        : (isToday ? "Save today's log" : "Save this day's log");
    
    final symptomCount = isSimplified ? _countSymptomsOnly() : _countSymptoms();

    // Show period buttons only for personas who bleed.
    final profile = widget.storage.profile;
    final showPeriodButtons = profile != null &&
        (profile.cycleType == CycleType.periods ||
         profile.pregnancyOutcome == PregnancyOutcome.postpartum ||
         profile.pregnancyOutcome == PregnancyOutcome.recovery);

    return Scaffold(
      backgroundColor: CircaColors.bg,
      appBar: AppBar(
        backgroundColor: CircaColors.bg,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.5),
          child: Container(color: CircaColors.line, height: 1.5),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: CircaColors.ink),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: true,
        title: CircaHeaderLockup(
          title: "Track",
          logoSize: 17,
          angle: widget.storage.computeLogoAngle(_selectedDate),
          logoColor: CircaColors.brandSage,
          textStyle: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: CircaColors.ink,
          ),
        ),
        actions: isSimplified
            ? [
                IconButton(
                  icon: Icon(
                    Icons.check,
                    color: _hasUnsavedChanges
                        ? CircaColors.brandSage
                        : CircaColors.muted,
                  ),
                  disabledColor: CircaColors.muted,
                  tooltip: 'Save',
                  onPressed: _hasUnsavedChanges ? _saveSimplifiedLog : null,
                ),
                const SizedBox(width: 8),
              ]
            : [
                IconButton(
                  icon: const Icon(Icons.calendar_today_outlined, color: CircaColors.ink),
                  onPressed: _openCalendarPicker,
                ),
                const SizedBox(width: 8),
              ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(vertical: isSimplified ? 0 : 16),
              child: SafeArea(
                top: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isSimplified)
                      TrackMonthCalendar(
                        visibleMonth: _visibleMonth,
                        selectedDate: _selectedDate,
                        today: today,
                        loggedDates: _getLoggedDates(),
                        onDateSelected: _selectDate,
                        onMonthChanged: _changeMonth,
                        onTodayPressed: () => _selectDate(today),
                      )
                    else
                      _buildHorizontalDateStrip(today),
                    SizedBox(height: isSimplified ? 20 : 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: CircaColors.title),
                        const SizedBox(height: 20),
                        
                        // Period Buttons — shown only for personas who bleed
                        if (!isSimplified && showPeriodButtons) _buildPeriodButtons(),
                        if (!isSimplified && showPeriodButtons) const SizedBox(height: 16),
                        
                        // Symptoms Row
                        _buildHubRow(
                          "Symptoms", 
                          symptomCount > 0
                              ? "$symptomCount logged"
                              : (isSimplified
                                  ? "Log how you're feeling"
                                  : "Log how you're feeling, add notes"), 
                          _openSymptoms,
                          showChevron: true,
                          isActive: symptomCount > 0,
                        ),
                        
                        const SizedBox(height: 12),

                        if (isSimplified) ...[
                          _buildNotesCard(),
                          const SizedBox(height: 16),
                        ] else ...[
                          // BBT Row
                          _buildHubRow(
                            "Basal Body Temp", 
                            _log.basalBodyTemperature != null ? "${_log.basalBodyTemperature}°" : "Add temp", 
                            _openBBTSheet,
                            isActive: _log.basalBodyTemperature != null,
                          ),
                          
                          const SizedBox(height: 12),
                          
                          // Intercourse Row
                          _buildHubRow(
                            "Log intercourse", 
                            _log.intercourseProtected != null 
                                ? (_log.intercourseProtected! ? "With protection" : "Without protection") 
                                : "None", 
                            _openIntercourseSheet,
                            isActive: _log.intercourseProtected != null,
                          ),
                          
                          const SizedBox(height: 12),
                          
                          // Contraception Row
                          _buildHubRow(
                            "Started contraception / IUD", 
                            _log.contraceptionType ?? "None", 
                            _openContraceptionSheet,
                            isActive: _log.contraceptionType != null,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                ),
              ),
            ),
          ),
          
          // Save Button Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
            decoration: const BoxDecoration(
              color: CircaColors.bg,
              border: Border(top: BorderSide(color: CircaColors.line, width: 1.5)),
            ),
            child: SafeArea(
              top: false,
              child: CircaButton(
                label: saveText,
                onPressed: isSimplified ? _saveSimplifiedLog : _saveLog,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CircaColors.line, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            "Notes",
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
              color: CircaColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notesController,
            minLines: 3,
            maxLines: 6,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(
              fontSize: 14,
              color: CircaColors.ink,
              height: 1.45,
            ),
            decoration: InputDecoration(
              hintText: "Add notes (e.g., intercourse, contraception/IUD, or context)...",
              hintStyle: CircaColors.helpText.copyWith(fontSize: 13.5),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHubRow(String title, String subtitle, VoidCallback onTap, {bool showChevron = false, bool isActive = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
        decoration: BoxDecoration(
          color: isActive ? CircaColors.apricot : CircaColors.paper,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isActive ? CircaColors.clay : CircaColors.line, width: 1.5),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16, color: isActive ? CircaColors.clay : CircaColors.ink)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: CircaColors.helpText.copyWith(fontSize: 13, color: isActive ? CircaColors.clay.withValues(alpha: 0.8) : CircaColors.muted)),
                ],
              ),
            ),
            if (showChevron) const Icon(Icons.arrow_forward_ios, size: 16, color: CircaColors.muted),
          ],
        ),
      ),
    );
  }

  Future<void> _handlePeriodEndedTap() async {
    if (_log.periodEnded) {
      setState(() => _log = _log.copyWith(periodEnded: false));
      return;
    }

    final allLogs = widget.storage.getAllLogs();
    final selNorm = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);

    final starts = allLogs
        .where((l) => l.periodStarted)
        .map((l) => DateTime(l.date.year, l.date.month, l.date.day))
        .toList();
    if (_log.periodStarted && !starts.any((d) => d.isAtSameMomentAs(selNorm))) {
      starts.add(selNorm);
    }
    starts.sort();

    final matchingStart = starts.where((s) => s.isBefore(selNorm) || s.isAtSameMomentAs(selNorm)).lastOrNull;

    if (matchingStart != null) {
      final gap = CycleMath.daysBetween(matchingStart, selNorm);
      if (gap > 30) {
        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            backgroundColor: CircaColors.paper,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text("Confirm Period End", style: TextStyle(fontWeight: FontWeight.w600, color: CircaColors.ink)),
            content: Text("Log bleeding for $gap days?", style: const TextStyle(fontSize: 16, color: CircaColors.ink)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text("Cancel", style: TextStyle(color: CircaColors.muted, fontWeight: FontWeight.w600)),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text("Confirm", style: TextStyle(color: CircaColors.clay, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );

        if (confirmed == true && mounted) {
          setState(() => _log = _log.copyWith(periodEnded: true));
        }
        return;
      }
    }

    setState(() => _log = _log.copyWith(periodEnded: true));
  }

  void _handlePeriodStartedTap() {
    setState(() => _log = _log.copyWith(periodStarted: !_log.periodStarted));
  }

  Widget _buildPeriodButtons() {
    final startedLog = _log.periodStarted;
    final endedLog = _log.periodEnded;

    return Row(
      children: [
        Expanded(
          child: _periodBtn(
            "Period started",
            startedLog ? "already logged" : "tap to log",
            startedLog,
            _handlePeriodStartedTap,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _periodBtn(
            "Period ended",
            endedLog ? "already logged" : "tap to log",
            endedLog,
            _handlePeriodEndedTap,
          ),
        ),
      ],
    );
  }

  Widget _periodBtn(String title, String sub, bool isLogged, VoidCallback onTap) {
    final borderColor =
        isLogged ? CircaColors.clay : CircaColors.brandSage.withValues(alpha: 0.35);
    final textColor = isLogged ? CircaColors.clay : CircaColors.brandSage;
    return Material(
      color: isLogged ? CircaColors.apricot : Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        splashColor: CircaColors.accentSoft,
        highlightColor: CircaColors.accentSoft.withValues(alpha: 0.65),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: borderColor,
              width: isLogged ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  height: 1.15,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: CircaColors.helpText.copyWith(
                  fontSize: 10.5,
                  height: 1.15,
                  color: textColor.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
