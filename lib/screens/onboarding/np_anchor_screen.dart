import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../models/onboarding_data.dart';
import '../common/components.dart';
import 'np_symptoms_screen.dart';
import '../../services/storage_service.dart';
import 'package:circa_app/utils/app_clock.dart';

class NpAnchorScreen extends StatefulWidget {
  final OnboardingData data;
  final StorageService? storage;

  const NpAnchorScreen({super.key, required this.data, this.storage});

  @override
  State<NpAnchorScreen> createState() => _NpAnchorScreenState();
}

class _NpAnchorScreenState extends State<NpAnchorScreen> {
  String? _selectedAnchor;
  DateTime? _selectedDate;
  int? _customInterval;

  final Map<String, int> _intervals = {
    "Shot day": 7,
    "New pill pack": 28,
    "New patch or ring": 28,
    "A day of my own": 30,
  };

  final Map<String, String> _subtitles = {
    "Shot day": "e.g. testosterone or another injection",
    "New pill pack": "the first pill of each pack",
    "New patch or ring": "when you change it",
    "A day of my own": "name your own recurring marker",
  };

  final Map<String, IconData> _icons = {
    "Shot day": Icons.vaccines_outlined,
    "New pill pack": Icons.medication_outlined,
    "New patch or ring": Icons.album_outlined,
    "A day of my own": Icons.star_border,
  };

  void _selectAnchor(String anchor) {
    setState(() {
      if (_selectedAnchor == anchor) {
        _selectedAnchor = null;
        _selectedDate = null;
        _customInterval = null;
      } else {
        _selectedAnchor = anchor;
        _selectedDate = null; // Reset date on new anchor
        _customInterval = null;
      }
    });
  }

  Future<void> _pickCustomInterval(String anchor) async {
    final defaultInterval = _intervals[anchor]!;
    final controller = TextEditingController(
      text: (_customInterval ?? defaultInterval).toString(),
    );
    String? errorText;

    final result = await showDialog<int>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final parsedPreview = int.tryParse(controller.text.trim());
            final showShortIntervalNotice =
                parsedPreview != null && parsedPreview >= 1 && parsedPreview < 7;

            return AlertDialog(
              backgroundColor: CircaColors.bg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text(
                "Anchor interval",
                style: TextStyle(fontWeight: FontWeight.w600, color: CircaColors.ink),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Choose how often this repeats (1–90 days). Default for $anchor is $defaultInterval days.",
                    style: CircaColors.helpText.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    onChanged: (_) => setDialogState(() => errorText = null),
                    decoration: InputDecoration(
                      labelText: "Days",
                      errorText: errorText,
                      filled: true,
                      fillColor: CircaColors.paper,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: CircaColors.line, width: 1.5),
                      ),
                    ),
                  ),
                  AnchorShortIntervalNotice(visible: showShortIntervalNotice),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Cancel", style: TextStyle(color: CircaColors.muted)),
                ),
                TextButton(
                  onPressed: () {
                    final parsed = int.tryParse(controller.text.trim());
                    if (parsed == null || parsed < 1 || parsed > 90) {
                      setDialogState(() => errorText = "Enter a number from 1 to 90");
                      return;
                    }
                    Navigator.pop(context, parsed);
                  },
                  child: const Text(
                    "Save",
                    style: TextStyle(color: CircaColors.accentDeep, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != null && mounted) {
      setState(() => _customInterval = result);
    }
  }

  Future<void> _pickDate() async {
    final now = AppClock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: now.subtract(const Duration(days: 300)),
      lastDate: now,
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
      setState(() => _selectedDate = picked);
    }
  }

  void _onContinue() {
    Map<String, dynamic>? anchorData;
    if (_selectedAnchor != null && _selectedDate != null) {
      final defaultInterval = _intervals[_selectedAnchor!]!;
      anchorData = {
        'type': _selectedAnchor,
        'date': _selectedDate!.toIso8601String(),
        'interval': _customInterval ?? defaultInterval,
        'isDefaultInterval': _customInterval == null,
      };
    }

    final newData = widget.data.copyWith(anchor: anchorData);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => NpSymptomsScreen(data: newData, storage: widget.storage)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CircaColors.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const BackButton(color: CircaColors.ink),
        title: _buildProgressBar(),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 26),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    Text("YOUR RHYTHM", style: CircaColors.eyebrow),
                    const SizedBox(height: 12),
                    Text("Want to anchor your cycle to a day?", style: CircaColors.title),
                    const SizedBox(height: 12),
                    Text(
                      "An anchor gives your charts a steady starting point to spot patterns over time. Pick what fits, or skip.",
                      style: CircaColors.helpText,
                    ),
                    const SizedBox(height: 32),
                    
                    ..._intervals.keys.map((anchor) => _buildAnchorOption(anchor)),
                    
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
              child: CircaButton(
                label: (_selectedAnchor != null && _selectedDate != null) ? "Continue" : "Skip for now",
                onPressed: _onContinue,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(4, (index) {
        return Container(
          width: 24,
          height: 4,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: index <= 1 ? CircaColors.clay : CircaColors.line,
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }

  Widget _buildAnchorOption(String anchor) {
    final isSelected = _selectedAnchor == anchor;
    
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          GestureDetector(
            onTap: () => _selectAnchor(anchor),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isSelected ? CircaColors.accentSoft : CircaColors.paper,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected ? CircaColors.accentDeep : CircaColors.line, 
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Icon(_icons[anchor], color: isSelected ? CircaColors.accentDeep : CircaColors.ink, size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          anchor, 
                          style: TextStyle(
                            fontSize: 16, 
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600, 
                            color: isSelected ? CircaColors.accentDeep : CircaColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subtitles[anchor]!, 
                          style: CircaColors.helpText.copyWith(
                            color: isSelected ? CircaColors.accentDeep.withOpacity(0.8) : CircaColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            child: isSelected 
                ? Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("MOST RECENT ${anchor.toUpperCase()}", style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: CircaColors.muted,
                          letterSpacing: 0.5,
                        )),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: _pickDate,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                            decoration: BoxDecoration(
                              color: CircaColors.paper,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: CircaColors.line, width: 1.5),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _selectedDate != null 
                                      ? DateFormat.yMMMMd().format(_selectedDate!)
                                      : "Select a date",
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: _selectedDate != null ? CircaColors.ink : CircaColors.muted,
                                  ),
                                ),
                                const Icon(Icons.calendar_today_outlined, color: CircaColors.ink, size: 20),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              "INTERVAL",
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: CircaColors.muted,
                                letterSpacing: 0.5,
                              ),
                            ),
                            if (_customInterval != null)
                              GestureDetector(
                                onTap: () => setState(() => _customInterval = null),
                                child: const Text(
                                  "Reset to default",
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: CircaColors.accentDeep,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: CircaColors.paper,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: CircaColors.line, width: 1.5),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => _pickCustomInterval(anchor),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        "Every ${_customInterval ?? _intervals[anchor]!} ${(_customInterval ?? _intervals[anchor]!) == 1 ? 'day' : 'days'}",
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                          color: CircaColors.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _customInterval == null
                                            ? "Default: every ${_intervals[anchor]!} days"
                                            : "Custom (default: ${_intervals[anchor]!} days)",
                                        style: CircaColors.helpText.copyWith(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.remove_circle_outline, color: CircaColors.accentDeep),
                                    onPressed: () {
                                      final current = _customInterval ?? _intervals[anchor]!;
                                      if (current > 1) {
                                        setState(() => _customInterval = current - 1);
                                      }
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.add_circle_outline, color: CircaColors.accentDeep),
                                    onPressed: () {
                                      final current = _customInterval ?? _intervals[anchor]!;
                                      if (current < 90) {
                                        setState(() => _customInterval = current + 1);
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        AnchorShortIntervalNotice(
                          visible: (_customInterval ?? _intervals[anchor]!) < 7,
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
