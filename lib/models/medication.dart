class Medication {
  final String id;
  final String name;
  final String dosage;
  final String dailyDosage;
  final String frequency; // 'everyday' | 'every_week' | 'specific_days' | 'as_needed'
  final List<int> specificDays; // 1..7 (Mon..Sun)
  final List<String> times; // "HH:mm" strings
  final bool isReminderEnabled;
  final String reminderMode; // 'atTime' | 'minutesBefore'
  final int reminderMinutesBefore;

  Medication({
    required this.id,
    required this.name,
    this.dosage = '',
    this.dailyDosage = '',
    required this.frequency,
    this.specificDays = const [],
    this.times = const [],
    this.isReminderEnabled = false,
    this.reminderMode = 'atTime',
    this.reminderMinutesBefore = 15,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'dosage': dosage,
      'dailyDosage': dailyDosage,
      'frequency': frequency,
      'specificDays': specificDays,
      'times': times,
      'isReminderEnabled': isReminderEnabled,
      'reminderEnabled': isReminderEnabled,
      'reminderMode': reminderMode,
      'reminderMinutesBefore': reminderMinutesBefore,
    };
  }

  factory Medication.fromJson(Map<String, dynamic> json) {
    return Medication(
      id: json['id'] as String,
      name: json['name'] as String,
      dosage: json['dosage'] as String? ?? '',
      dailyDosage: json['dailyDosage'] as String? ?? '',
      frequency: json['frequency'] as String,
      specificDays: (json['specificDays'] as List<dynamic>?)?.map((e) => e as int).toList() ?? [],
      times: (json['times'] as List<dynamic>?)?.map((e) => e as String).toList() ?? [],
      isReminderEnabled: (json['isReminderEnabled'] as bool?) ??
          (json['reminderEnabled'] as bool?) ??
          false,
      reminderMode: json['reminderMode'] as String? ?? 'atTime',
      reminderMinutesBefore: json['reminderMinutesBefore'] as int? ?? 15,
    );
  }

  static String formatTimeString(String hhmm, {int subtractMinutes = 0}) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return hhmm;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return hhmm;

    var totalMinutes = (hour * 60 + minute - subtractMinutes) % (24 * 60);
    if (totalMinutes < 0) totalMinutes += 24 * 60;

    final h24 = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    final period = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    return '$h12:${m.toString().padLeft(2, '0')} $period';
  }

  String formatSummary() {
    final parts = <String>[];

    final trimmedDosage = dosage.trim();
    final trimmedDaily = dailyDosage.trim();
    if (trimmedDosage.isNotEmpty && trimmedDaily.isNotEmpty) {
      parts.add('$trimmedDosage ($trimmedDaily/day)');
    } else if (trimmedDosage.isNotEmpty) {
      parts.add(trimmedDosage);
    } else if (trimmedDaily.isNotEmpty) {
      parts.add('$trimmedDaily/day');
    }

    switch (frequency) {
      case 'everyday':
        parts.add('Everyday');
        break;
      case 'every_week':
        parts.add('Every week');
        break;
      case 'specific_days':
        const days = ['M', 'T', 'W', 'Th', 'F', 'Sa', 'Su'];
        final sortedDays = [...specificDays]..sort();
        final selectedDaysStr = sortedDays
            .where((d) => d >= 1 && d <= 7)
            .map((d) => days[d - 1])
            .join(', ');
        if (selectedDaysStr.isNotEmpty) {
          parts.add(selectedDaysStr);
        }
        break;
      case 'as_needed':
        parts.add('As needed');
        break;
    }

    if (frequency != 'as_needed' && times.isNotEmpty) {
      final formattedTimes = times.map((t) => formatTimeString(t)).join(', ');
      if (isReminderEnabled &&
          reminderMode == 'minutesBefore' &&
          reminderMinutesBefore > 0) {
        parts.add('$formattedTimes (${reminderMinutesBefore}m before)');
      } else {
        parts.add(formattedTimes);
      }
    }

    return parts.join(' · ');
  }
}
