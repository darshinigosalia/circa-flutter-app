import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/colors.dart';
import '../../models/medication.dart';
import '../../services/storage_service.dart';
import '../common/circa_time_picker.dart';
import 'package:circa_app/utils/app_clock.dart';

class AddMedicationModal extends StatefulWidget {
  final StorageService storage;
  final Medication? medication;

  const AddMedicationModal({super.key, required this.storage, this.medication});

  @override
  State<AddMedicationModal> createState() => _AddMedicationModalState();
}

class _AddMedicationModalState extends State<AddMedicationModal>
    with TickerProviderStateMixin {
  static const List<int> _quickMinuteOptions = [5, 10, 15, 30];

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _dosageController = TextEditingController();
  final TextEditingController _customMinutesController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late final AnimationController _hintAnimController;
  late final AnimationController _bobController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _arrowBobAnimation;
  bool _showScrollHint = false;

  String _frequency = 'everyday'; // 'everyday', 'every_week', 'specific_days', 'as_needed'
  final Set<int> _specificDays = {}; // 1..7 for Mon..Sun
  List<TimeOfDay> _selectedTimes = [const TimeOfDay(hour: 8, minute: 0)];
  bool _isReminderEnabled = false;
  String _reminderMode = 'atTime'; // 'atTime' | 'minutesBefore'
  int _reminderMinutesBefore = 15;
  String? _errorText;
  String? _reminderErrorText;

  @override
  void initState() {
    super.initState();
    if (widget.medication != null) {
      final med = widget.medication!;
      _nameController.text = med.name;
      _dosageController.text = med.dosage;
      _frequency = med.frequency;
      _specificDays.addAll(med.specificDays);
      _isReminderEnabled = med.isReminderEnabled;
      _reminderMode = med.reminderMode == 'minutesBefore' ? 'minutesBefore' : 'atTime';
      _reminderMinutesBefore = med.reminderMinutesBefore > 0 ? med.reminderMinutesBefore : 15;

      if (med.times.isNotEmpty) {
        final parsed = <TimeOfDay>[];
        for (final t in med.times) {
          final parts = t.split(':');
          if (parts.length == 2) {
            final h = int.tryParse(parts[0]);
            final m = int.tryParse(parts[1]);
            if (h != null && m != null) {
              parsed.add(TimeOfDay(hour: h, minute: m));
            }
          }
        }
        if (parsed.isNotEmpty) {
          _selectedTimes = parsed;
        }
      }
    }
    _customMinutesController.text = _reminderMinutesBefore.toString();

    _hintAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _hintAnimController,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _hintAnimController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    _bobController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _arrowBobAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 4.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 4.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 4.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 4.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 4.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 4.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 1,
      ),
    ]).animate(_bobController);

    _scrollController.addListener(_updateScrollHintVisibility);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateScrollHintVisibility();
    });
  }

  void _updateScrollHintVisibility() {
    final shouldShow = _scrollController.hasClients &&
        _scrollController.position.maxScrollExtent > 0 &&
        _scrollController.position.pixels <
            _scrollController.position.maxScrollExtent - 16;
    if (shouldShow == _showScrollHint) return;
    setState(() {
      _showScrollHint = shouldShow;
    });
    if (shouldShow) {
      _hintAnimController.forward();
      _bobController.forward(from: 0);
    } else {
      _hintAnimController.reverse();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateScrollHintVisibility);
    _scrollController.dispose();
    _hintAnimController.dispose();
    _bobController.dispose();
    _nameController.dispose();
    _dosageController.dispose();
    _customMinutesController.dispose();
    super.dispose();
  }

  String _toHhmm(TimeOfDay t) {
    return "${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}";
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = "Please enter a medication name.");
      return;
    }
    if (_frequency == 'specific_days' && _specificDays.isEmpty) {
      setState(() => _errorText = "Please select at least one day.");
      return;
    }

    int minutesBefore = _reminderMinutesBefore;
    if (_isReminderEnabled && _reminderMode == 'minutesBefore') {
      final parsed = int.tryParse(_customMinutesController.text.trim());
      if (parsed == null || parsed <= 0) {
        setState(() => _reminderErrorText = "Enter 1 or more minutes.");
        return;
      }
      minutesBefore = parsed;
    }

    // Clear errors
    setState(() {
      _errorText = null;
      _reminderErrorText = null;
    });

    final List<String> formattedTimes = _frequency == 'as_needed'
        ? []
        : _selectedTimes.map(_toHhmm).toList();

    final sortedDays = _specificDays.toList()..sort();

    final med = Medication(
      id: widget.medication?.id ?? AppClock.now().millisecondsSinceEpoch.toString(),
      name: name,
      dosage: _dosageController.text.trim(),
      frequency: _frequency,
      specificDays: _frequency == 'specific_days' ? sortedDays : [],
      times: formattedTimes,
      isReminderEnabled: _isReminderEnabled,
      reminderMode: _reminderMode,
      reminderMinutesBefore: minutesBefore,
    );

    await widget.storage.saveMedication(med);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _pickTime(int index) async {
    final picked = await showCircaTimePicker(
      context: context,
      initialTime: _selectedTimes[index],
    );
    if (picked != null) {
      setState(() {
        _selectedTimes[index] = picked;
      });
    }
  }

  InputDecoration _roundedInputDecoration({
    String? labelText,
    String? hintText,
    String? errorText,
    String? suffixText,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      hintStyle: const TextStyle(color: CircaColors.muted, fontSize: 14),
      labelStyle: const TextStyle(color: CircaColors.muted),
      suffixText: suffixText,
      suffixStyle: const TextStyle(color: CircaColors.muted, fontWeight: FontWeight.w500),
      filled: true,
      fillColor: CircaColors.bg,
      errorText: errorText,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: CircaColors.brandSage, width: 1.5),
      ),
    );
  }

  String _buildReminderPreviewText() {
    if (_frequency == 'as_needed' || _selectedTimes.isEmpty) {
      return '';
    }
    if (_reminderMode == 'atTime') {
      final formatted = _selectedTimes
          .map((t) => Medication.formatTimeString(_toHhmm(t)))
          .join(', ');
      return 'Notifies at $formatted';
    }
    final offset = _reminderMinutesBefore > 0 ? _reminderMinutesBefore : 0;
    final previews = _selectedTimes.map((t) {
      final hhmm = _toHhmm(t);
      final scheduled = Medication.formatTimeString(hhmm);
      final reminder = Medication.formatTimeString(hhmm, subtractMinutes: offset);
      return '$scheduled → $reminder';
    }).join('  ·  ');
    return previews;
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.medication != null;
    final mediaQuery = MediaQuery.of(context);
    final availableHeight =
        (mediaQuery.size.height - mediaQuery.viewInsets.bottom).clamp(0.0, double.infinity);
    final sheetHeight =
        (mediaQuery.size.height * 0.85).clamp(0.0, availableHeight);

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: SizedBox(
        height: sheetHeight,
        child: Container(
          decoration: const BoxDecoration(
            color: CircaColors.paper,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 16, 26, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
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
                        Text(
                          isEditing ? "Save changes" : "Add medication",
                          style: CircaColors.title.copyWith(fontSize: 20),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    NotificationListener<ScrollMetricsNotification>(
                      onNotification: (_) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _updateScrollHintVisibility();
                        });
                        return false;
                      },
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(26, 8, 26, 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [

            TextField(
              controller: _nameController,
              decoration: _roundedInputDecoration(
                labelText: "Medication name",
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 20),

            const Text(
              "AMOUNT",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: CircaColors.muted,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _dosageController,
              decoration: _roundedInputDecoration(
                hintText: "e.g., 1 tablet or 500 mg",
              ),
            ),
            const SizedBox(height: 24),

            const Text(
              "FREQUENCY",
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
                _buildFreqChip("Everyday", 'everyday'),
                _buildFreqChip("Every Week", 'every_week'),
                _buildFreqChip("Specific Days", 'specific_days'),
                _buildFreqChip("As Needed", 'as_needed'),
              ],
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: _frequency == 'specific_days'
                  ? Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: ["M", "T", "W", "Th", "F", "Sa", "Su"]
                            .asMap()
                            .entries
                            .map((entry) {
                          final dayIndex = entry.key + 1; // 1..7
                          final isSelected = _specificDays.contains(dayIndex);
                          return ChoiceChip(
                            label: Text(entry.value),
                            selected: isSelected,
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _specificDays.add(dayIndex);
                                } else {
                                  _specificDays.remove(dayIndex);
                                }
                              });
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
                        }).toList(),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: _frequency != 'as_needed'
                  ? Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "TIMES",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CircaColors.muted,
                            ),
                          ),
                          const SizedBox(height: 12),
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _selectedTimes.length,
                            itemBuilder: (context, index) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: () => _pickTime(index),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 14,
                                          ),
                                          decoration: BoxDecoration(
                                            color: CircaColors.bg,
                                            borderRadius: BorderRadius.circular(14),
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                _selectedTimes[index].format(context),
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  color: CircaColors.ink,
                                                ),
                                              ),
                                              const Icon(
                                                Icons.access_time,
                                                size: 18,
                                                color: CircaColors.ink,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_selectedTimes.length > 1)
                                      IconButton(
                                        icon: const Icon(
                                          Icons.remove_circle_outline,
                                          color: CircaColors.muted,
                                        ),
                                        onPressed: () {
                                          setState(() {
                                            _selectedTimes.removeAt(index);
                                          });
                                        },
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _selectedTimes.add(
                                  const TimeOfDay(hour: 12, minute: 0),
                                );
                              });
                            },
                            icon: const Icon(
                              Icons.add,
                              color: CircaColors.brandSage,
                              size: 20,
                            ),
                            label: const Text(
                              "Add another time",
                              style: TextStyle(
                                color: CircaColors.brandSage,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Reminder",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                Switch(
                  value: _isReminderEnabled,
                  onChanged: (val) => setState(() {
                    _isReminderEnabled = val;
                    if (!val) _reminderErrorText = null;
                  }),
                  activeTrackColor: CircaColors.brandSage.withValues(alpha: 0.3),
                  activeThumbColor: CircaColors.brandSage,
                ),
              ],
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              child: _isReminderEnabled
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "REMINDER TIMING",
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
                              _buildReminderModeChip(
                                "At scheduled time",
                                'atTime',
                              ),
                              _buildReminderModeChip(
                                "Minutes before",
                                'minutesBefore',
                              ),
                            ],
                          ),
                          if (_reminderMode == 'minutesBefore') ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ..._quickMinuteOptions.map((mins) {
                                  final isSelected =
                                      _reminderMinutesBefore == mins;
                                  return ChoiceChip(
                                    label: Text("${mins}m"),
                                    selected: isSelected,
                                    onSelected: (selected) {
                                      if (selected) {
                                        setState(() {
                                          _reminderMinutesBefore = mins;
                                          _customMinutesController.text =
                                              mins.toString();
                                          _reminderErrorText = null;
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
                                  width: 112,
                                  child: TextField(
                                    controller: _customMinutesController,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.digitsOnly,
                                    ],
                                    onChanged: (value) {
                                      final parsed = int.tryParse(value.trim());
                                      setState(() {
                                        if (parsed != null && parsed > 0) {
                                          _reminderMinutesBefore = parsed;
                                          _reminderErrorText = null;
                                        }
                                      });
                                    },
                                    decoration: _roundedInputDecoration(
                                      labelText: "Custom",
                                      suffixText: "min",
                                      errorText: _reminderErrorText,
                                    ).copyWith(
                                      isDense: true,
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (_buildReminderPreviewText().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: CircaColors.accentSoft,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _buildReminderPreviewText(),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: CircaColors.brandSage,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 12,
                      child: IgnorePointer(
                        child: Center(
                          child: SlideTransition(
                            position: _slideAnimation,
                            child: FadeTransition(
                              opacity: _fadeAnimation,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color: CircaColors.ink,
                                  borderRadius: BorderRadius.circular(100),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.16),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      "More options below",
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
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  26,
                  14,
                  26,
                  24 + mediaQuery.padding.bottom,
                ),
                decoration: const BoxDecoration(
                  color: CircaColors.warmCream,
                  border: Border(
                    top: BorderSide(color: CircaColors.line, width: 1),
                  ),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CircaColors.brandSage,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'HankenGrotesque',
                      ),
                    ),
                    child: Text(isEditing ? "Save changes" : "Add medication"),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReminderModeChip(String label, String value) {
    final isSelected = _reminderMode == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _reminderMode = value;
            _reminderErrorText = null;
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

  Widget _buildFreqChip(String label, String value) {
    final isSelected = _frequency == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _frequency = value;
            // Clear specific days if changing away from it
            if (value != 'specific_days') {
              _specificDays.clear();
            }
          });
        }
      },
      selectedColor: CircaColors.accentSoft,
      backgroundColor: CircaColors.bg,
      labelStyle: TextStyle(
        color: isSelected ? CircaColors.brandSage : CircaColors.ink,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
      ),
      side: BorderSide(color: isSelected ? CircaColors.brandSage : CircaColors.line),
    );
  }
}
