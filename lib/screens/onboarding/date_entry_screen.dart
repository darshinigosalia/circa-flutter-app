import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/colors.dart';
import '../../models/onboarding_data.dart';
import '../common/components.dart';
import 'fertile_opt_in_screen.dart';
import '../track/forgot_period_screen.dart';
import '../../services/storage_service.dart';
import 'package:circa_app/utils/app_clock.dart';

import '../home/period_calendar_bottom_sheet.dart';
import '../../utils/cycle_math.dart';

class DateEntryScreen extends StatefulWidget {
  final OnboardingData data;
  final StorageService? storage;

  const DateEntryScreen({super.key, required this.data, this.storage});

  @override
  State<DateEntryScreen> createState() => _DateEntryScreenState();
}

class _DateEntryScreenState extends State<DateEntryScreen> {
  DateTime? _selectedStartDate;
  DateTime? _selectedEndDate;

  @override
  void initState() {
    super.initState();
    _selectedStartDate = widget.data.lastPeriod;
    if (_selectedStartDate != null && widget.data.periodLengthInDays != null) {
      _selectedEndDate = _selectedStartDate!.add(Duration(days: widget.data.periodLengthInDays! - 1));
    }
  }

  Future<void> _pickDate() async {
    final result = await PeriodCalendarBottomSheet.show(
      context,
      storage: widget.storage,
      initialFocusedDate: _selectedStartDate,
      initialRangeStart: _selectedStartDate,
      initialRangeEnd: _selectedEndDate,
      title: "When was your last period?",
      actionLabel: "Confirm Dates",
      returnRangeOnly: true,
    );

    if (result is DateTimeRange) {
      setState(() {
        _selectedStartDate = result.start;
        _selectedEndDate = result.end.isAtSameMomentAs(result.start) ? null : result.end;
      });
    }
  }

  String _formatSelectedDates() {
    if (_selectedStartDate == null) return "Select Dates";
    if (_selectedEndDate == null || _selectedStartDate!.isAtSameMomentAs(_selectedEndDate!)) {
      return DateFormat.yMMMMd().format(_selectedStartDate!);
    }
    return "${DateFormat("MMM d").format(_selectedStartDate!)} – ${DateFormat("MMM d, y").format(_selectedEndDate!)}";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const BackButton(color: CircaColors.ink),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              Text("FINDING YOUR RHYTHM", style: CircaColors.eyebrow),
              const SizedBox(height: 12),
              Text("When was your last period?", style: CircaColors.title),
              const SizedBox(height: 12),
              Text(
                "Select the start and end date of your last period; your best guess is also okay",
                style: CircaColors.helpText,
              ),
              const SizedBox(height: 32),
              
              // Date Field
              GestureDetector(
                onTap: _pickDate,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: CircaColors.paper,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: CircaColors.line, width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "LAST PERIOD",
                        style: CircaColors.eyebrow.copyWith(
                          color: CircaColors.muted,
                          fontSize: 10,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatSelectedDates(),
                        style: TextStyle(
                          fontSize: 16,
                          color: _selectedStartDate == null ? CircaColors.muted : CircaColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              
              const Spacer(),
              
              CircaButton(
                label: "Continue",
                onPressed: _selectedStartDate == null ? null : () {
                  final periodDays = (_selectedStartDate != null && _selectedEndDate != null)
                      ? (CycleMath.daysBetween(_selectedStartDate!, _selectedEndDate!) + 1)
                      : (widget.data.periodLengthInDays ?? 4);

                  final newData = widget.data.copyWith(
                    lastPeriod: _selectedStartDate,
                    periodLengthInDays: periodDays,
                  );
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => FertileOptInScreen(data: newData, storage: widget.storage)),
                  );
                },
              ),
              const SizedBox(height: 16),
              Center(
                child: GestureDetector(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => ForgotPeriodScreen(data: widget.data, storage: widget.storage)),
                    );
                  },
                  child: Text(
                    "Can't remember your last period? →",
                    style: CircaColors.helpText.copyWith(
                      color: CircaColors.muted,
                      decoration: TextDecoration.underline,
                      decorationStyle: TextDecorationStyle.dashed,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}
