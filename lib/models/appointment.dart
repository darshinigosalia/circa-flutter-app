import 'package:intl/intl.dart';
import '../utils/app_clock.dart';

class Appointment {
  final String id;
  final String name;
  final DateTime date;
  final String? time; // "HH:mm" or "hh:mm a"
  final bool isReminderEnabled;
  final String repeatRule; // 'none' | 'weekly' | 'biweekly' | 'monthly'
  final String endType; // 'never' | 'untilDueDate' | 'afterCount' | 'onDate'
  final int? endCount;
  final DateTime? endDate;

  Appointment({
    required this.id,
    required this.name,
    required this.date,
    this.time,
    this.isReminderEnabled = false,
    this.repeatRule = 'none',
    this.endType = 'never',
    this.endCount,
    this.endDate,
  });

  bool get isRecurring => repeatRule != 'none';

  String get repeatLabel {
    switch (repeatRule) {
      case 'weekly':
        return 'Weekly';
      case 'biweekly':
        return 'Every 2 weeks';
      case 'monthly':
        return 'Monthly';
      default:
        return 'One-time';
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'date': date.toIso8601String(),
      'time': time,
      'isReminderEnabled': isReminderEnabled,
      'repeatRule': repeatRule,
      'endType': endType,
      'endCount': endCount,
      'endDate': endDate?.toIso8601String(),
    };
  }

  factory Appointment.fromJson(Map<String, dynamic> json) {
    return Appointment(
      id: json['id'] as String,
      name: json['name'] as String,
      date: DateTime.parse(json['date'] as String),
      time: json['time'] as String?,
      isReminderEnabled: json['isReminderEnabled'] as bool? ?? false,
      repeatRule: json['repeatRule'] as String? ?? 'none',
      endType: json['endType'] as String? ?? 'never',
      endCount: json['endCount'] as int?,
      endDate: json['endDate'] != null
          ? DateTime.tryParse(json['endDate'] as String)
          : null,
    );
  }

  static DateTime _normalize(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime _addMonthsClamped(DateTime start, int monthsToAdd) {
    final totalMonths = (start.year * 12 + (start.month - 1)) + monthsToAdd;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final daysInTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final clampedDay = start.day > daysInTargetMonth ? daysInTargetMonth : start.day;
    return DateTime(targetYear, targetMonth, clampedDay);
  }

  DateTime _occurrenceAt(int index) {
    final start = _normalize(date);
    switch (repeatRule) {
      case 'weekly':
        return start.add(Duration(days: 7 * index));
      case 'biweekly':
        return start.add(Duration(days: 14 * index));
      case 'monthly':
        return _addMonthsClamped(start, index);
      default:
        return start;
    }
  }

  bool _withinEndCondition(DateTime occ, int index) {
    if (endType == 'afterCount' && endCount != null) {
      return index < endCount!;
    }
    if ((endType == 'onDate' || endType == 'untilDueDate') && endDate != null) {
      return !occ.isAfter(_normalize(endDate!));
    }
    return true;
  }

  /// Returns all occurrences in [fromDate, ...] up to [limit] items.
  List<DateTime> upcomingOccurrences({DateTime? fromDate, int limit = 3}) {
    final from = _normalize(fromDate ?? AppClock.now());
    if (!isRecurring) {
      final single = _normalize(date);
      return single.isBefore(from) ? [] : [single];
    }

    final results = <DateTime>[];
    for (int i = 0; i < 500 && results.length < limit; i++) {
      final occ = _occurrenceAt(i);
      if (!_withinEndCondition(occ, i)) break;
      if (!occ.isBefore(from)) {
        results.add(occ);
      }
    }
    return results;
  }

  DateTime? nextOccurrenceOnOrAfter(DateTime fromDate) {
    final list = upcomingOccurrences(fromDate: fromDate, limit: 1);
    return list.isEmpty ? null : list.first;
  }

  String formatSummary({DateTime? referenceDate}) {
    final timeSuffix = (time != null && time!.isNotEmpty) ? ' · $time' : '';
    if (!isRecurring) {
      return '${DateFormat('MMM d').format(date)}$timeSuffix';
    }
    final next = nextOccurrenceOnOrAfter(referenceDate ?? AppClock.now());
    if (next == null) {
      return '$repeatLabel · Ended';
    }
    return '$repeatLabel · Next: ${DateFormat('MMM d').format(next)}$timeSuffix';
  }
}
