import 'package:flutter/material.dart';
import '../../models/cycle_type.dart';
import '../../models/day_log.dart';
import '../../models/pregnancy_outcome.dart';
import '../../models/user_profile.dart';
import '../../theme/colors.dart';

/// Returns true strictly for non-bleeding, non-pregnant users
/// (`CycleType.noPeriods`, not pregnant, no postpartum/recovery outcome).
bool isNonBleedingNonPregnantProfile(UserProfile? profile) {
  return profile != null &&
      profile.cycleType == CycleType.noPeriods &&
      !profile.isPregnant &&
      profile.pregnancyOutcome == null;
}

/// Supported chart modes across the app lifecycle.
///
/// [menopause] is a structured placeholder ready for menopause-specific
/// trackers and chart views without affecting [cycle] or [pregnancy].
enum ChartMode {
  cycle,
  pregnancy,
  menopause,
}

/// Resolves the active [ChartMode] from [profile], or returns [override]
/// when explicitly provided (e.g. for previews or tests).
ChartMode resolveChartMode(UserProfile? profile, {ChartMode? override}) {
  if (override != null) return override;
  if (profile == null) return ChartMode.cycle;
  if (profile.isPregnant ||
      profile.pregnancyOutcome == PregnancyOutcome.postpartum ||
      profile.pregnancyOutcome == PregnancyOutcome.recovery) {
    return ChartMode.pregnancy;
  }
  return ChartMode.cycle;
}

/// Distinct vector glyph shapes for each tracked log row.
enum TrackerSymbolShape {
  bleedingFlow,
  discharge,
  cramps,
  fatigue,
  headaches,
  bloating,
  breastTenderness,
  nausea,
  skinAcne,
  moodChanges,
  sleep,
  libido,
  appetite,
  pain,
  energy,
  basalBodyTemp,
  intercourse,
  contraceptionIud,
  customLogsNotes,
  feeding,
  menopausePlaceholder,
  hormonePill,
  hormoneIud,
  hormonePatch,
  hormoneGaht,
  hormoneTestosterone,
  hormoneHrt,
  hormoneFertility,
  hormoneOther,
}

/// Metadata and value-extraction logic for a single row in the Day × Tracked logs matrix.
class TrackerDefinition {
  final String id;
  final String label;
  final TrackerSymbolShape shape;
  final Color color;
  final Set<ChartMode> supportedModes;
  final bool isMenopausePlaceholder;
  final String? Function(DayLog log) extractDetail;

  const TrackerDefinition({
    required this.id,
    required this.label,
    required this.shape,
    required this.color,
    required this.supportedModes,
    required this.extractDetail,
    this.isMenopausePlaceholder = false,
  });

  bool supportsMode(ChartMode mode) => supportedModes.contains(mode);
}

/// Placeholder hook configuration for Menopause mode.
class MenopausePlaceholderConfig {
  final String title;
  final String subtitle;
  final List<TrackerDefinition> placeholderTrackers;

  const MenopausePlaceholderConfig({
    this.title = 'Menopause mode charts',
    this.subtitle =
        'Dedicated menopause-specific trackers and timeline views are ready to connect here.',
    required this.placeholderTrackers,
  });

  static final MenopausePlaceholderConfig defaultConfig =
      MenopausePlaceholderConfig(
    placeholderTrackers: [
      TrackerDefinition(
        id: 'menopause_hot_flashes',
        label: 'Hot flashes',
        shape: TrackerSymbolShape.menopausePlaceholder,
        color: CircaColors.clay,
        supportedModes: const {ChartMode.menopause},
        isMenopausePlaceholder: true,
        extractDetail: (log) => log.symptoms['Hot flashes'],
      ),
      TrackerDefinition(
        id: 'menopause_night_sweats',
        label: 'Night sweats',
        shape: TrackerSymbolShape.sleep,
        color: CircaColors.brandSage,
        supportedModes: const {ChartMode.menopause},
        isMenopausePlaceholder: true,
        extractDetail: (log) => log.symptoms['Night sweats'],
      ),
      TrackerDefinition(
        id: 'menopause_joint_stiffness',
        label: 'Joint stiffness',
        shape: TrackerSymbolShape.pain,
        color: const Color(0xFF7A4E48),
        supportedModes: const {ChartMode.menopause},
        isMenopausePlaceholder: true,
        extractDetail: (log) => log.symptoms['Joint stiffness'],
      ),
      TrackerDefinition(
        id: 'menopause_brain_fog',
        label: 'Brain fog',
        shape: TrackerSymbolShape.fatigue,
        color: CircaColors.accent,
        supportedModes: const {ChartMode.menopause},
        isMenopausePlaceholder: true,
        extractDetail: (log) => log.symptoms['Brain fog'],
      ),
    ],
  );
}

/// Registry of all standard trackers and mode-filtering helpers.
class ChartTrackerRegistry {
  static String? _symptomDetail(DayLog log, String key, [String? altKey]) {
    final val = log.symptoms[key] ?? (altKey != null ? log.symptoms[altKey] : null);
    if (val == null || val.trim().isEmpty) return null;
    return val;
  }

  static final List<TrackerDefinition> allStandardTrackers = [
    TrackerDefinition(
      id: 'bleeding_flow',
      label: 'Bleeding flow',
      shape: TrackerSymbolShape.bleedingFlow,
      color: const Color(0xFF5C4B3B),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) {
        if (log.bleedingFlowLevel != null) {
          final colour = log.bleedingFlowColour;
          return colour != null && colour.isNotEmpty
              ? '${log.bleedingFlowLevel} ($colour)'
              : log.bleedingFlowLevel;
        }
        final spotting = log.symptoms['Spotting'];
        if (spotting != null && spotting.isNotEmpty) {
          return 'Spotting ($spotting)';
        }
        if (log.periodStarted) return 'Period started';
        if (log.periodEnded) return 'Period ended';
        return null;
      },
    ),
    TrackerDefinition(
      id: 'discharge',
      label: 'Discharge',
      shape: TrackerSymbolShape.discharge,
      color: CircaColors.accent,
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) {
        if (log.dischargeAmount == null && log.dischargeColour == null) {
          return null;
        }
        final parts = <String>[
          if (log.dischargeAmount != null && log.dischargeAmount!.isNotEmpty)
            log.dischargeAmount!,
          if (log.dischargeColour != null && log.dischargeColour!.isNotEmpty)
            log.dischargeColour!,
        ];
        return parts.isEmpty ? null : parts.join(' · ');
      },
    ),
    TrackerDefinition(
      id: 'cramps',
      label: 'Cramps',
      shape: TrackerSymbolShape.cramps,
      color: CircaColors.clay,
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Cramps'),
    ),
    TrackerDefinition(
      id: 'fatigue',
      label: 'Fatigue',
      shape: TrackerSymbolShape.fatigue,
      color: const Color(0xFF4A5D6E),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Fatigue'),
    ),
    TrackerDefinition(
      id: 'headaches',
      label: 'Headaches',
      shape: TrackerSymbolShape.headaches,
      color: const Color(0xFF7A4E48),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Headaches'),
    ),
    TrackerDefinition(
      id: 'bloating',
      label: 'Bloating',
      shape: TrackerSymbolShape.bloating,
      color: const Color(0xFF6B7B5E),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Bloating'),
    ),
    TrackerDefinition(
      id: 'breast_tenderness',
      label: 'Breast tenderness',
      shape: TrackerSymbolShape.breastTenderness,
      color: const Color(0xFF9C6B53),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Breast tenderness'),
    ),
    TrackerDefinition(
      id: 'nausea',
      label: 'Nausea',
      shape: TrackerSymbolShape.nausea,
      color: const Color(0xFF4E6E5D),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Nausea'),
    ),
    TrackerDefinition(
      id: 'skin_acne',
      label: 'Skin / acne',
      shape: TrackerSymbolShape.skinAcne,
      color: const Color(0xFF8A5A3C),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Skin / acne'),
    ),
    TrackerDefinition(
      id: 'mood_changes',
      label: 'Mood changes',
      shape: TrackerSymbolShape.moodChanges,
      color: CircaColors.brandSage,
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Mood changes', 'Mood'),
    ),
    TrackerDefinition(
      id: 'sleep',
      label: 'Sleep',
      shape: TrackerSymbolShape.sleep,
      color: const Color(0xFF3D5166),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Sleep'),
    ),
    TrackerDefinition(
      id: 'libido',
      label: 'Libido',
      shape: TrackerSymbolShape.libido,
      color: const Color(0xFF8B4D57),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Libido'),
    ),
    TrackerDefinition(
      id: 'appetite',
      label: 'Appetite',
      shape: TrackerSymbolShape.appetite,
      color: const Color(0xFF6D6247),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Appetite'),
    ),
    TrackerDefinition(
      id: 'pain',
      label: 'Pain',
      shape: TrackerSymbolShape.pain,
      color: const Color(0xFFA33E3E),
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Pain'),
    ),
    TrackerDefinition(
      id: 'energy',
      label: 'Energy',
      shape: TrackerSymbolShape.energy,
      color: CircaColors.brandSage,
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Energy'),
    ),
    TrackerDefinition(
      id: 'basal_body_temp',
      label: 'Basal Body Temp',
      shape: TrackerSymbolShape.basalBodyTemp,
      color: CircaColors.clay,
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) => log.basalBodyTemperature != null
          ? '${log.basalBodyTemperature!.toStringAsFixed(1)}°'
          : null,
    ),
    TrackerDefinition(
      id: 'intercourse',
      label: 'Intercourse',
      shape: TrackerSymbolShape.intercourse,
      color: CircaColors.accentDeep,
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) {
        if (log.intercourseProtected == null) return null;
        return log.intercourseProtected! ? 'Protected' : 'Unprotected';
      },
    ),
    TrackerDefinition(
      id: 'contraception_iud',
      label: 'Started contraception / IUD',
      shape: TrackerSymbolShape.contraceptionIud,
      color: CircaColors.accentDeep,
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) {
        if (log.contraceptionType == null ||
            log.contraceptionType!.trim().isEmpty) {
          return null;
        }
        return log.contraceptionType;
      },
    ),
    TrackerDefinition(
      id: 'custom_logs_notes',
      label: 'Custom logs & Notes',
      shape: TrackerSymbolShape.customLogsNotes,
      color: CircaColors.ink,
      supportedModes: const {ChartMode.cycle, ChartMode.pregnancy},
      extractDetail: (log) {
        final parts = <String>[];
        if (log.customSymptoms.isNotEmpty) {
          final customStr = log.customSymptoms
              .map((c) => c.detail.isNotEmpty ? '${c.name}: ${c.detail}' : c.name)
              .join(', ');
          parts.add(customStr);
        }
        if (log.notes.trim().isNotEmpty) {
          parts.add(log.notes.trim());
        }
        return parts.isEmpty ? null : parts.join(' · ');
      },
    ),
    TrackerDefinition(
      id: 'feeding',
      label: 'Feeding',
      shape: TrackerSymbolShape.feeding,
      color: const Color(0xFF3B5247),
      // Feeding (Breastfeeding, Formula, Mixed) is included in Pregnancy mode only.
      supportedModes: const {ChartMode.pregnancy},
      extractDetail: (log) => _symptomDetail(log, 'Feeding'),
    ),
  ];

  static const List<Color> _hormoneEarthyPalette = [
    Color(0xFF3B5247), // Forest sage
    Color(0xFF5C4B3B), // Warm umber
    Color(0xFF4A5D6A), // Muted slate
  ];

  static bool isHormoneTrackerId(String id) => id.startsWith('hormone_');

  /// Returns all trackers available for [mode], optionally tailored to [profile].
  ///
  /// Strictly for non-bleeding, non-pregnant users (`isNonBleedingNonPregnantProfile`),
  /// `bleeding_flow` is removed and replaced with separate entries for each
  /// hormone / contraception method selected in onboarding or settings.
  static List<TrackerDefinition> trackersForMode(
    ChartMode mode, {
    UserProfile? profile,
  }) {
    if (mode == ChartMode.menopause) {
      return MenopausePlaceholderConfig.defaultConfig.placeholderTrackers;
    }

    final standard = allStandardTrackers.where((t) => t.supportsMode(mode));

    if (mode == ChartMode.cycle && isNonBleedingNonPregnantProfile(profile)) {
      final hormoneTrackers = _buildHormoneTrackers(profile!);
      return [
        ...hormoneTrackers,
        ...standard.where((t) => t.id != 'bleeding_flow'),
      ];
    }

    return standard.toList();
  }

  static List<TrackerDefinition> _buildHormoneTrackers(UserProfile profile) {
    final rawMethods = <String>[];
    final seenNormalized = <String>{};

    void addMethod(String? raw) {
      if (raw == null) return;
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed == 'None / Custom') return;
      final key = _displayHormoneLabel(trimmed).toLowerCase();
      if (seenNormalized.add(key)) {
        rawMethods.add(trimmed);
      }
    }

    for (final h in profile.hormones) {
      addMethod(h);
    }
    final anchorType = profile.anchor?['type'] as String?;
    addMethod(anchorType);

    final trackers = <TrackerDefinition>[];
    final usedIds = <String>{};

    for (int i = 0; i < rawMethods.length; i++) {
      final raw = rawMethods[i];
      final label = _displayHormoneLabel(raw);
      final baseId = 'hormone_${_slugify(label)}';
      var id = baseId;
      var suffix = 2;
      while (!usedIds.add(id)) {
        id = '${baseId}_$suffix';
        suffix++;
      }

      final style = _styleForHormoneMethod(raw, fallbackIndex: i);

      trackers.add(
        TrackerDefinition(
          id: id,
          label: label,
          shape: style.shape,
          color: style.color,
          supportedModes: const {ChartMode.cycle},
          extractDetail: (log) => _extractHormoneDetail(log, raw, label),
        ),
      );
    }

    return trackers;
  }

  static String _displayHormoneLabel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('Other: ')) {
      final custom = trimmed.substring('Other: '.length).trim();
      if (custom.isNotEmpty) return custom;
    }
    return trimmed;
  }

  static String _slugify(String input) {
    final lower = input.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final stripped = lower.replaceAll(RegExp(r'^_+|_+$'), '');
    return stripped.isEmpty ? 'entry' : stripped;
  }

  static ({TrackerSymbolShape shape, Color color}) _styleForHormoneMethod(
    String raw, {
    required int fallbackIndex,
  }) {
    final lower = raw.toLowerCase();
    if (lower.contains('pill')) {
      return (
        shape: TrackerSymbolShape.hormonePill,
        color: _hormoneEarthyPalette[0],
      );
    }
    if (lower == 'iud' || lower.contains('iud')) {
      return (
        shape: TrackerSymbolShape.hormoneIud,
        color: _hormoneEarthyPalette[1],
      );
    }
    if (lower.contains('implant') || lower.contains('patch')) {
      return (
        shape: TrackerSymbolShape.hormonePatch,
        color: _hormoneEarthyPalette[2],
      );
    }
    if (lower.contains('gaht') || lower.contains('gender-affirming')) {
      return (
        shape: TrackerSymbolShape.hormoneGaht,
        color: _hormoneEarthyPalette[0],
      );
    }
    if (lower.contains('testosterone')) {
      return (
        shape: TrackerSymbolShape.hormoneTestosterone,
        color: _hormoneEarthyPalette[2],
      );
    }
    if (lower.contains('hrt') || lower.contains('hormone replacement')) {
      return (
        shape: TrackerSymbolShape.hormoneHrt,
        color: _hormoneEarthyPalette[1],
      );
    }
    if (lower.contains('fertility')) {
      return (
        shape: TrackerSymbolShape.hormoneFertility,
        color: _hormoneEarthyPalette[0],
      );
    }
    return (
      shape: TrackerSymbolShape.hormoneOther,
      color: _hormoneEarthyPalette[fallbackIndex % _hormoneEarthyPalette.length],
    );
  }

  static String? _extractHormoneDetail(
    DayLog log,
    String rawMethod,
    String displayLabel,
  ) {
    final rawLower = rawMethod.trim().toLowerCase();
    final labelLower = displayLabel.trim().toLowerCase();

    bool matches(String candidate) {
      final c = candidate.trim().toLowerCase();
      return c == rawLower || c == labelLower;
    }

    if (log.contraceptionType != null &&
        log.contraceptionType!.trim().isNotEmpty &&
        matches(log.contraceptionType!)) {
      return log.contraceptionType!.trim();
    }

    for (final entry in log.symptoms.entries) {
      if (matches(entry.key)) {
        return entry.value.trim().isNotEmpty
            ? entry.value.trim()
            : displayLabel;
      }
    }

    for (final cs in log.customSymptoms) {
      if (matches(cs.name)) {
        return cs.detail.trim().isNotEmpty ? cs.detail.trim() : cs.name;
      }
    }

    return null;
  }
}

/// Represents a single day column on the X-axis of the matrix chart.
class ChartDayEntry {
  final DateTime date;
  final String primaryLabel;
  final String secondaryLabel;
  final String fullDayLabel;
  final DayLog? log;

  const ChartDayEntry({
    required this.date,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.fullDayLabel,
    this.log,
  });
}

/// Selected cell data for interactive tooltip/callout inspection.
class SelectedCellInspection {
  final ChartDayEntry day;
  final TrackerDefinition tracker;
  final String detail;

  const SelectedCellInspection({
    required this.day,
    required this.tracker,
    required this.detail,
  });
}
