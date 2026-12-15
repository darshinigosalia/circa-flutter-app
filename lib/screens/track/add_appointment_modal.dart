import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../models/appointment.dart';
import '../../services/storage_service.dart';
import 'package:circa_app/utils/app_clock.dart';
import 'package:circa_app/utils/pregnancy_math.dart';

class AddAppointmentModal extends StatefulWidget {
  final StorageService storage;
  final Appointment? appointment;

  const AddAppointmentModal({super.key, required this.storage, this.appointment});

  @override
  State<AddAppointmentModal> createState() => _AddAppointmentModalState();
}

class _AddAppointmentModalState extends State<AddAppointmentModal> {
  static const List<int> _quickVisitCounts = [4, 6, 8];

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _customCountController = TextEditingController();

  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _isReminderEnabled = false;
  String _repeatRule = 'none'; // 'none', 'weekly', 'biweekly', 'monthly'
  String _endType = 'never'; // 'never', 'untilDueDate', 'afterCount', 'onDate'
  int _endCount = 4;
  DateTime? _endDate;
  String? _errorText;
  String? _repeatErrorText;

  DateTime? get _pregnancyDueDate {
    final profile = widget.storage.profile;
    if (profile != null && profile.isPregnant && profile.lastPeriod != null) {
      return PregnancyMath.getDueDate(profile.lastPeriod!);
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.appointment != null) {
      final appt = widget.appointment!;
      _nameController.text = appt.name;
      _selectedDate = appt.date;
      _isReminderEnabled = appt.isReminderEnabled;
      _repeatRule = appt.repeatRule;
      _endType = appt.endType;
      _endCount = (appt.endCount != null && appt.endCount! > 0) ? appt.endCount! : 4;
      _endDate = appt.endDate;

      if (appt.time != null && appt.time!.isNotEmpty) {
        _selectedTime = _parseTimeOfDay(appt.time!);
      }
    }
    _customCountController.text = _endCount.toString();
  }

  TimeOfDay? _parseTimeOfDay(String raw) {
    try {
      final upper = raw.trim().toUpperCase();
      final isPm = upper.contains('PM');
      final isAm = upper.contains('AM');
      final cleaned = upper.replaceAll(RegExp(r'[^0-9:]'), '');
      final parts = cleaned.split(':');
      if (parts.length < 2) return null;
      var hour = int.parse(parts[0]);
      final min = int.parse(parts[1]);
      if (isPm && hour < 12) hour += 12;
      if (isAm && hour == 12) hour = 0;
      if (hour < 0 || hour > 23 || min < 0 || min > 59) return null;
      return TimeOfDay(hour: hour, minute: min);
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _customCountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = "Please enter an appointment name.");
      return;
    }
    if (_selectedDate == null) {
      setState(() => _errorText = "Please select a date.");
      return;
    }

    int? resolvedEndCount;
    DateTime? resolvedEndDate;
    if (_repeatRule != 'none') {
      if (_endType == 'afterCount') {
        final parsed = int.tryParse(_customCountController.text.trim());
        if (parsed == null || parsed <= 0) {
          setState(() => _repeatErrorText = "Enter 1 or more visits.");
          return;
        }
        resolvedEndCount = parsed;
      } else if (_endType == 'onDate') {
        if (_endDate == null) {
          setState(() => _repeatErrorText = "Please select an end date.");
          return;
        }
        final startNorm = DateTime(
          _selectedDate!.year,
          _selectedDate!.month,
          _selectedDate!.day,
        );
        final endNorm = DateTime(
          _endDate!.year,
          _endDate!.month,
          _endDate!.day,
        );
        if (endNorm.isBefore(startNorm)) {
          setState(() => _repeatErrorText = "End date must be on or after the start date.");
          return;
        }
        resolvedEndDate = endNorm;
      } else if (_endType == 'untilDueDate') {
        resolvedEndDate = _pregnancyDueDate;
      }
    }

    setState(() {
      _errorText = null;
      _repeatErrorText = null;
    });

    final String? timeString = _selectedTime?.format(context);

    final appt = Appointment(
      id: widget.appointment?.id ?? AppClock.now().millisecondsSinceEpoch.toString(),
      name: name,
      date: _selectedDate!,
      time: timeString,
      isReminderEnabled: _isReminderEnabled,
      repeatRule: _repeatRule,
      endType: _repeatRule == 'none' ? 'never' : _endType,
      endCount: resolvedEndCount,
      endDate: resolvedEndDate,
    );

    await widget.storage.saveAppointment(appt);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _pickDate() async {
    final now = AppClock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365 * 2)),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: CircaColors.clay,
              onPrimary: Colors.white,
              surface: CircaColors.bg,
              onSurface: CircaColors.ink,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? const TimeOfDay(hour: 9, minute: 0),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: CircaColors.clay,
              onPrimary: Colors.white,
              surface: CircaColors.bg,
              onSurface: CircaColors.ink,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  Future<void> _pickEndDate() async {
    final now = AppClock.now();
    final initial = _endDate ?? _selectedDate ?? now;
    final first = _selectedDate ?? now.subtract(const Duration(days: 365));
    final safeInitial = initial.isBefore(first) ? first : initial;
    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: first,
      lastDate: now.add(const Duration(days: 365 * 3)),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: CircaColors.brandSage,
              onPrimary: Colors.white,
              surface: CircaColors.bg,
              onSurface: CircaColors.ink,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _endDate = picked;
        _repeatErrorText = null;
      });
    }
  }

  Widget _buildRepeatChip(String label, String value) {
    final isSelected = _repeatRule == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      checkmarkColor: CircaColors.brandSage,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _repeatRule = value;
            _repeatErrorText = null;
          });
        }
      },
      selectedColor: CircaColors.accentSoft,
      backgroundColor: CircaColors.bg,
      labelStyle: TextStyle(
        color: isSelected ? CircaColors.brandSage : CircaColors.ink,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
      ),
      side: BorderSide(
        color: isSelected ? CircaColors.brandSage : CircaColors.line,
      ),
    );
  }

  Widget _buildEndTypeChip(String label, String value) {
    final isSelected = _endType == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      checkmarkColor: CircaColors.brandSage,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _endType = value;
            _repeatErrorText = null;
          });
        }
      },
      selectedColor: CircaColors.accentSoft,
      backgroundColor: CircaColors.bg,
      labelStyle: TextStyle(
        color: isSelected ? CircaColors.brandSage : CircaColors.ink,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
      ),
      side: BorderSide(
        color: isSelected ? CircaColors.brandSage : CircaColors.line,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.appointment != null;
    final dueDate = _pregnancyDueDate;

    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 32,
        left: 26,
        right: 26,
        top: 16,
      ),
      decoration: const BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: CircaColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(isEditing ? "Save changes" : "Add appointment", style: CircaColors.title.copyWith(fontSize: 20)),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 24),
            
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: "Appointment name",
                labelStyle: const TextStyle(color: CircaColors.muted),
                filled: true,
                fillColor: CircaColors.bg,
                errorText: _errorText,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: CircaColors.brandSage, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 16),
            
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _pickDate,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      decoration: BoxDecoration(
                        color: CircaColors.bg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _selectedDate != null ? DateFormat.yMMMd().format(_selectedDate!) : "Date",
                        style: TextStyle(color: _selectedDate != null ? CircaColors.ink : CircaColors.muted, fontSize: 16),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: _pickTime,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      decoration: BoxDecoration(
                        color: CircaColors.bg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _selectedTime != null ? _selectedTime!.format(context) : "Time (opt)",
                        style: TextStyle(color: _selectedTime != null ? CircaColors.ink : CircaColors.muted, fontSize: 16),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),
            const Text(
              "REPEAT",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: CircaColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildRepeatChip("One-time", 'none'),
                _buildRepeatChip("Weekly", 'weekly'),
                _buildRepeatChip("Every 2 Weeks", 'biweekly'),
                _buildRepeatChip("Monthly", 'monthly'),
              ],
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: _repeatRule != 'none'
                  ? Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "ENDS",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CircaColors.muted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _buildEndTypeChip("Never", 'never'),
                              if (dueDate != null)
                                _buildEndTypeChip("Until due date", 'untilDueDate'),
                              _buildEndTypeChip("After X visits", 'afterCount'),
                              _buildEndTypeChip("On date", 'onDate'),
                            ],
                          ),
                          if (_endType == 'untilDueDate' && dueDate != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: CircaColors.accentSoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                "Ends on due date (${DateFormat.yMMMd().format(dueDate)})",
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: CircaColors.brandSage,
                                ),
                              ),
                            ),
                          ],
                          if (_endType == 'afterCount') ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ..._quickVisitCounts.map((count) {
                                  final isSelected = _endCount == count;
                                  return ChoiceChip(
                                    label: Text("$count visits"),
                                    selected: isSelected,
                                    checkmarkColor: CircaColors.brandSage,
                                    onSelected: (selected) {
                                      if (selected) {
                                        setState(() {
                                          _endCount = count;
                                          _customCountController.text =
                                              count.toString();
                                          _repeatErrorText = null;
                                        });
                                      }
                                    },
                                    selectedColor: CircaColors.accentSoft,
                                    backgroundColor: CircaColors.bg,
                                    labelStyle: TextStyle(
                                      color: isSelected
                                          ? CircaColors.brandSage
                                          : CircaColors.ink,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                    side: BorderSide(
                                      color: isSelected
                                          ? CircaColors.brandSage
                                          : CircaColors.line,
                                    ),
                                  );
                                }),
                                SizedBox(
                                  width: 118,
                                  child: TextField(
                                    controller: _customCountController,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    onChanged: (value) {
                                      final parsed = int.tryParse(value.trim());
                                      setState(() {
                                        if (parsed != null && parsed > 0) {
                                          _endCount = parsed;
                                          _repeatErrorText = null;
                                        }
                                      });
                                    },
                                    decoration: InputDecoration(
                                      labelText: "Custom",
                                      suffixText: "visits",
                                      labelStyle: const TextStyle(
                                        color: CircaColors.muted,
                                      ),
                                      suffixStyle: const TextStyle(
                                        color: CircaColors.muted,
                                        fontSize: 12,
                                      ),
                                      filled: true,
                                      fillColor: CircaColors.bg,
                                      errorText: _repeatErrorText,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        borderSide: BorderSide.none,
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(14),
                                        borderSide: const BorderSide(
                                          color: CircaColors.brandSage,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (_endType == 'onDate') ...[
                            const SizedBox(height: 12),
                            GestureDetector(
                              onTap: _pickEndDate,
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: CircaColors.bg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: _repeatErrorText != null
                                      ? Border.all(color: Colors.red.shade700)
                                      : null,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _endDate != null
                                          ? DateFormat.yMMMd().format(_endDate!)
                                          : "Select end date",
                                      style: TextStyle(
                                        color: _endDate != null
                                            ? CircaColors.ink
                                            : CircaColors.muted,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.calendar_today_outlined,
                                      size: 18,
                                      color: CircaColors.muted,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_repeatErrorText != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                _repeatErrorText!,
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text("Reminder", style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Switch(
                  value: _isReminderEnabled,
                  onChanged: (val) => setState(() => _isReminderEnabled = val),
                  activeTrackColor: CircaColors.brandSage.withValues(alpha: 0.3),
                  activeThumbColor: CircaColors.brandSage,
                ),
              ],
            ),
            
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CircaColors.brandSage,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontFamily: 'HankenGrotesque'),
                ),
                child: Text(isEditing ? "Save changes" : "Add appointment"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
