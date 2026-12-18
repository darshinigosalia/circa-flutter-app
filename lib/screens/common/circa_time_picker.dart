import 'package:flutter/material.dart';
import '../../theme/colors.dart';

/// Displays a time picker dialog styled with circa's warm, minimalist palette.
Future<TimeOfDay?> showCircaTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    builder: (context, child) {
      final baseTheme = CircaColors.theme;
      return Theme(
        data: baseTheme.copyWith(
          colorScheme: const ColorScheme.light(
            primary: CircaColors.brandSage,
            onPrimary: Colors.white,
            secondary: CircaColors.brandSage,
            onSecondary: Colors.white,
            tertiary: CircaColors.brandSage,
            tertiaryContainer: CircaColors.brandSage,
            onTertiaryContainer: Colors.white,
            surface: CircaColors.warmCream,
            onSurface: CircaColors.ink,
            outline: CircaColors.line,
          ),
          dialogTheme: const DialogThemeData(
            insetPadding: EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          ),
          timePickerTheme: TimePickerThemeData(
            backgroundColor: CircaColors.warmCream,
            elevation: 0,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: CircaColors.line, width: 1),
            ),
            helpTextStyle: CircaColors.eyebrow.copyWith(
              fontSize: 13,
              letterSpacing: 1.4,
              color: CircaColors.ink,
            ),
            hourMinuteColor: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? CircaColors.brandSage
                  : CircaColors.bg,
            ),
            hourMinuteTextColor: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? CircaColors.paper
                  : CircaColors.ink,
            ),
            hourMinuteTextStyle: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w500,
              height: 1.1,
            ),
            hourMinuteShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: CircaColors.line, width: 1),
            ),
            timeSelectorSeparatorColor: const WidgetStatePropertyAll(
              CircaColors.ink,
            ),
            timeSelectorSeparatorTextStyle: const WidgetStatePropertyAll(
              TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w400,
                height: 1.1,
              ),
            ),
            dayPeriodColor: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? CircaColors.brandSage
                  : CircaColors.warmCream,
            ),
            dayPeriodTextColor: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? Colors.white
                  : CircaColors.ink,
            ),
            dayPeriodTextStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            dayPeriodBorderSide: const BorderSide(
              color: CircaColors.line,
              width: 1,
            ),
            dayPeriodShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            dialBackgroundColor: CircaColors.accentSoft,
            dialHandColor: CircaColors.brandSage,
            dialTextColor: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? CircaColors.paper
                  : CircaColors.ink,
            ),
            dialTextStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
            entryModeIconColor: CircaColors.brandSage,
            cancelButtonStyle: TextButton.styleFrom(
              foregroundColor: CircaColors.muted,
              textStyle: CircaColors.button.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            confirmButtonStyle: TextButton.styleFrom(
              foregroundColor: CircaColors.brandSage,
              textStyle: CircaColors.button.copyWith(fontSize: 15),
            ),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              fillColor: CircaColors.bg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CircaColors.line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: CircaColors.line),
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
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 316),
          child: child!,
        ),
      );
    },
  );
}
