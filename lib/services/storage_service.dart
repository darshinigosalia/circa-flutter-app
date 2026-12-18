import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/day_log.dart';
import '../models/cycle_type.dart';
import '../models/user_profile.dart';
import '../models/medication.dart';
import '../models/appointment.dart';
import '../utils/cycle_extractor.dart';
import '../utils/cycle_math.dart';
import 'package:circa_app/utils/app_clock.dart';

final storageService = StorageService();

class StorageService extends ChangeNotifier {
  final String boxSuffix;

  StorageService({this.boxSuffix = ''});

  String get _boxLogs => 'logs$boxSuffix';
  String get _boxProfile => 'profile$boxSuffix';
  String get _boxMedications => 'medications$boxSuffix';
  String get _boxAppointments => 'appointments$boxSuffix';
  String get _boxSettings => 'settings$boxSuffix';
  static const String _profileKey = 'cycle_profile';
  
  final Map<String, DayLog> _logs = {}; // Keyed by YYYY-MM-DD
  UserProfile? _profile;
  
  bool _initialized = false;
  bool get isInitialized => _initialized;

  Future<void> init() async {
    // Open all required Hive boxes (idempotent, safe to call if already open)
    await Hive.openBox<String>(_boxLogs);
    await Hive.openBox<String>(_boxProfile);
    await Hive.openBox<String>(_boxMedications);
    await Hive.openBox<String>(_boxAppointments);
    await Hive.openBox(_boxSettings);

    final logsBox = Hive.box<String>(_boxLogs);
    final profileBox = Hive.box<String>(_boxProfile);
    
    // Load logs (skip corrupted records instead of crashing app boot)
    _logs.clear();
    for (var key in logsBox.keys) {
      final jsonStr = logsBox.get(key);
      if (jsonStr != null) {
        try {
          _logs[key.toString()] = DayLog.fromJson(jsonDecode(jsonStr));
        } catch (_) {}
      }
    }
    
    // Load profile
    final profileJson = profileBox.get(_profileKey);
    if (profileJson != null) {
      try {
        _profile = UserProfile.fromJson(jsonDecode(profileJson));
      } catch (_) {
        _profile = null;
      }
    }
    
    _initialized = true;
    notifyListeners();
  }

  UserProfile? get profile => _profile;
  DateTime? get mostRecentPeriodStart => _profile?.lastPeriod;
  bool get isFertilityVisible => _profile?.showFertility ?? false;

  /// Computes the cycle-progress rotation angle (in degrees) for the C + dot logo
  /// on [date] (defaults to today). Returns 0.0 when cycle tracking is paused,
  /// in peri/postmenopause, or when no cycle start is available.
  double computeLogoAngle([DateTime? date]) {
    if (!_initialized) return 0.0;
    final isPeriPostmenopause =
        getSetting('periPostmenopause', defaultValue: false) == true;
    final isPausePeriodTracking =
        getSetting('pausePeriodTracking', defaultValue: false) == true;
    if (isPeriPostmenopause || isPausePeriodTracking) return 0.0;

    final targetDate = CycleMath.normalizeDate(date ?? AppClock.now());
    final allLogs = getAllLogs();
    final lmp = mostRecentPeriodStart ?? _profile?.lastPeriod;
    final activeCycleStart = CycleMath.getActiveCycleStart(
      targetDate,
      allLogs,
      fallbackLastPeriod: lmp,
    );
    if (activeCycleStart == null) return 0.0;

    final cycleLengthInDays = allLogs.isNotEmpty
        ? CycleExtractor.calculatePredictedCycleLength(
            allLogs,
            fallbackCycleLength: _profile?.cycleLengthInDays ?? 28,
          )
        : (_profile?.cycleLengthInDays ?? 28);
    if (cycleLengthInDays <= 0) return 0.0;

    final dayInCycle = CycleMath.getDayInCycle(
      activeCycleStart,
      targetDate,
      cycleLengthInDays,
    );
    return ((dayInCycle - 1) / cycleLengthInDays) * 360.0;
  }

  Future<void> saveProfile(UserProfile profile) async {
    _profile = profile;
    final profileBox = Hive.box<String>(_boxProfile);
    await profileBox.put(_profileKey, jsonEncode(profile.toJson()));
    notifyListeners();
  }

  Future<void> seedFromOnboarding(UserProfile profile) async {
    await saveProfile(profile);
    
    if (profile.lastPeriod != null) {
      final logsBox = Hive.box<String>(_boxLogs);
      final now = AppClock.now();
      final startDate = CycleMath.normalizeDate(profile.lastPeriod!);
      final length = profile.periodLengthInDays > 0 ? profile.periodLengthInDays : 1;
      final endDate = CycleMath.addDays(startDate, length - 1);

      DateTime cur = startDate;
      while (!cur.isAfter(endDate)) {
        final isFirst = cur.isAtSameMomentAs(startDate);
        final isLast = cur.isAtSameMomentAs(endDate);
        final key = dateKey(cur);

        final existing = _logs[key];
        final seedLog = existing != null
            ? existing.copyWith(
                periodStarted: isFirst || existing.periodStarted,
                periodEnded: isLast || existing.periodEnded,
                bleedingFlowLevel: existing.bleedingFlowLevel ?? 'Medium',
              )
            : DayLog(
                date: cur,
                loggedAt: now,
                periodStarted: isFirst,
                periodEnded: isLast,
                bleedingFlowLevel: 'Medium',
              );

        _logs[key] = seedLog;
        await logsBox.put(key, jsonEncode(seedLog.toJson()));
        cur = CycleMath.addDays(cur, 1);
      }
    }
    
    notifyListeners();
  }

  DayLog? getLogForDate(DateTime date) {
    return _logs[dateKey(date)];
  }

  List<DayLog> getAllLogs() {
    return _logs.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  }

  Future<void> saveLog(DayLog log) async {
    final normalizedDate = DateTime(log.date.year, log.date.month, log.date.day);
    final key = dateKey(normalizedDate);
    
    _logs[key] = log;
    final logsBox = Hive.box<String>(_boxLogs);
    await logsBox.put(key, jsonEncode(log.toJson()));
    
    // Update menstrual prediction anchor & dynamic lengths only in periods mode
    // (strict isolation for noPeriods, pregnancy, postpartum, and recovery modes).
    if (_profile != null &&
        _profile!.cycleType == CycleType.periods &&
        !_profile!.isPregnant &&
        _profile!.pregnancyOutcome == null) {
      final allLogs = getAllLogs();
      final newCycleLength = CycleExtractor.calculatePredictedCycleLength(
        allLogs,
        fallbackCycleLength: _profile!.cycleLengthInDays,
      );
      final newPeriodLength = CycleExtractor.calculatePredictedPeriodLength(
        allLogs,
        fallbackPeriodLength: _profile!.periodLengthInDays,
      );

      final startDates = CycleMath.getPeriodStarts(allLogs);
      final latestStart = startDates.isNotEmpty ? startDates.last : null;
      final isStartDate = CycleMath.isPeriodBleedingLog(log);
      
      if (isStartDate && latestStart != null && (_profile!.lastPeriod == null || latestStart.isAfter(_profile!.lastPeriod!))) {
        await saveProfile(_profile!.copyWith(
          lastPeriod: latestStart,
          cycleLengthInDays: newCycleLength,
          periodLengthInDays: newPeriodLength,
          hasUnknownLastPeriod: false,
        ));
      } else if (!isStartDate && _profile!.lastPeriod != null && normalizedDate.isAtSameMomentAs(_profile!.lastPeriod!)) {
        await saveProfile(_profile!.copyWith(
          lastPeriod: latestStart,
          cycleLengthInDays: newCycleLength,
          periodLengthInDays: newPeriodLength,
        ));
      } else if (newCycleLength != _profile!.cycleLengthInDays || newPeriodLength != _profile!.periodLengthInDays) {
        await saveProfile(_profile!.copyWith(
          cycleLengthInDays: newCycleLength,
          periodLengthInDays: newPeriodLength,
        ));
      }
    }
    
    notifyListeners();
  }

  Future<void> deleteLog(DateTime date) async {
    final normalizedDate = DateTime(date.year, date.month, date.day);
    final key = dateKey(normalizedDate);
    _logs.remove(key);
    final logsBox = Hive.box<String>(_boxLogs);
    await logsBox.delete(key);

    if (_profile != null &&
        _profile!.cycleType == CycleType.periods &&
        !_profile!.isPregnant &&
        _profile!.pregnancyOutcome == null) {
      final allLogs = getAllLogs();
      final newCycleLength = CycleExtractor.calculatePredictedCycleLength(
        allLogs,
        fallbackCycleLength: _profile!.cycleLengthInDays,
      );
      final newPeriodLength = CycleExtractor.calculatePredictedPeriodLength(
        allLogs,
        fallbackPeriodLength: _profile!.periodLengthInDays,
      );
      final startDates = CycleMath.getPeriodStarts(allLogs);
      final latestStart = startDates.isNotEmpty ? startDates.last : null;

      if (_profile!.lastPeriod != null && normalizedDate.isAtSameMomentAs(_profile!.lastPeriod!)) {
        await saveProfile(_profile!.copyWith(
          lastPeriod: latestStart,
          cycleLengthInDays: newCycleLength,
          periodLengthInDays: newPeriodLength,
        ));
      } else if (newCycleLength != _profile!.cycleLengthInDays || newPeriodLength != _profile!.periodLengthInDays) {
        await saveProfile(_profile!.copyWith(
          cycleLengthInDays: newCycleLength,
          periodLengthInDays: newPeriodLength,
        ));
      }
    }
    notifyListeners();
  }

  static String dateKey(DateTime date) {
    return "${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
  }

  // Medications
  List<Medication> getAllMedications() {
    final box = Hive.box<String>(_boxMedications);
    final meds = <Medication>[];
    for (var key in box.keys) {
      final jsonStr = box.get(key);
      if (jsonStr != null) {
        try {
          meds.add(Medication.fromJson(jsonDecode(jsonStr)));
        } catch (_) {}
      }
    }
    return meds;
  }

  Future<void> saveMedication(Medication med) async {
    final box = Hive.box<String>(_boxMedications);
    await box.put(med.id, jsonEncode(med.toJson()));
    notifyListeners();
  }

  Future<void> deleteMedication(String id) async {
    final box = Hive.box<String>(_boxMedications);
    await box.delete(id);
    notifyListeners();
  }

  bool get appLockEnabled => Hive.box(_boxSettings).get('app_lock_enabled', defaultValue: false);
  Future<void> setAppLockEnabled(bool value) async {
    await Hive.box(_boxSettings).put('app_lock_enabled', value);
    notifyListeners();
  }

  String? get discreetIconName => Hive.box(_boxSettings).get('discreet_icon_name');
  Future<void> setDiscreetIconName(String? value) async {
    if (value == null) {
      await Hive.box(_boxSettings).delete('discreet_icon_name');
    } else {
      await Hive.box(_boxSettings).put('discreet_icon_name', value);
    }
    notifyListeners();
  }

  // Appointments
  List<Appointment> getAllAppointments() {
    final box = Hive.box<String>(_boxAppointments);
    final appts = <Appointment>[];
    for (var key in box.keys) {
      final jsonStr = box.get(key);
      if (jsonStr != null) {
        try {
          appts.add(Appointment.fromJson(jsonDecode(jsonStr)));
        } catch (_) {}
      }
    }
    appts.sort((a, b) => a.date.compareTo(b.date));
    return appts;
  }

  Future<void> saveAppointment(Appointment appt) async {
    final box = Hive.box<String>(_boxAppointments);
    await box.put(appt.id, jsonEncode(appt.toJson()));
    notifyListeners();
  }

  Future<void> deleteAppointment(String id) async {
    final box = Hive.box<String>(_boxAppointments);
    await box.delete(id);
    notifyListeners();
  }

  // Settings
  dynamic getSetting(String key, {dynamic defaultValue}) {
    final box = Hive.box<dynamic>(_boxSettings);
    return box.get(key, defaultValue: defaultValue);
  }

  Future<void> saveSetting(String key, dynamic value) async {
    final box = Hive.box<dynamic>(_boxSettings);
    await box.put(key, value);
    notifyListeners();
  }

  // Deletion
  Future<void> clearAllData() async {
    _logs.clear();
    _profile = null;
    await Hive.box<String>(_boxLogs).clear();
    await Hive.box<String>(_boxProfile).clear();
    await Hive.box<String>(_boxMedications).clear();
    await Hive.box<String>(_boxAppointments).clear();
    await Hive.box<dynamic>(_boxSettings).clear();
    notifyListeners();
  }
}
