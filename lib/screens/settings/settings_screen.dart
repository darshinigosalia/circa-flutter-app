import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'stealth_mode_screen.dart';
import '../../theme/colors.dart';
import '../../models/user_profile.dart';
import '../../models/cycle_type.dart';
import '../../models/pregnancy_outcome.dart';
import '../../services/storage_service.dart';
import '../../utils/route_resolver.dart';
import '../common/components.dart';
import '../onboarding/intro_screen.dart';
import '../track/med_track_screen.dart';
import 'package:circa_app/utils/app_clock.dart';

class SettingsScreen extends StatefulWidget {
  final StorageService storage;

  const SettingsScreen({super.key, required this.storage});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Reminders
  late bool _remindNextPeriod;
  late bool _remindFertileWindow;
  late bool _remindMedications;
  late bool _remindAppointments;

  // Home Screen
  late bool _periPostmenopause;
  late bool _pausePeriodTracking;

  bool _appLockEnabled = false;

  // Pregnancy section
  bool _isPregnantMode = false;
  bool _endPregnancyToggled = false;
  String _pregnantCountFrom = 'Last period';
  DateTime? _pregnantDate;

  // Contraception, hormones & other (for non-bleeding non-pregnant users)
  final Set<String> _selectedHormones = {};
  bool _otherHormoneSelected = false;
  final TextEditingController _otherHormoneController = TextEditingController();
  final Map<String, Map<String, dynamic>> _itemAnchors = {};

  static const String _privacyPolicyUrl =
      'https://darshinigosalia.github.io/circa-flutter-app/privacy';
  static const String _supportUrl =
      'https://darshinigosalia.github.io/circa-flutter-app/support';

  static const List<String> _contraceptionOptions = [
    "Birth control pill",
    "IUD",
    "Implant / patch",
  ];

  static const List<String> _hormoneTherapyOptions = [
    "Gender-affirming hormone therapy (GAHT)",
    "Testosterone",
    "Hormone replacement therapy (HRT)",
  ];

  static const List<String> _otherHormoneOptions = [
    "Fertility medication",
    "Other",
  ];

  @override
  void initState() {
    super.initState();
    _appLockEnabled = widget.storage.appLockEnabled;
    _remindNextPeriod = widget.storage.getSetting('remindNextPeriod', defaultValue: true);
    _remindFertileWindow = widget.storage.getSetting('remindFertileWindow', defaultValue: true);
    _remindMedications = widget.storage.getSetting('remindMedications', defaultValue: false);
    _remindAppointments = widget.storage.getSetting('remindAppointments', defaultValue: false);
    _periPostmenopause = widget.storage.getSetting('periPostmenopause', defaultValue: false);
    _pausePeriodTracking = widget.storage.getSetting('pausePeriodTracking', defaultValue: false);
    _initHormonesFromProfile();
  }

  void _initHormonesFromProfile() {
    final hormones = widget.storage.profile?.hormones ?? const [];
    _selectedHormones.clear();
    _otherHormoneSelected = false;
    _otherHormoneController.clear();
    for (final item in hormones) {
      if (item.startsWith('Other: ')) {
        _selectedHormones.add('Other');
        _otherHormoneSelected = true;
        _otherHormoneController.text = item.substring('Other: '.length);
      } else {
        _selectedHormones.add(item);
        if (item == 'Other') {
          _otherHormoneSelected = true;
        }
      }
    }
    final storedAnchors = widget.storage.getSetting('hormoneAnchors');
    _itemAnchors.clear();
    if (storedAnchors is Map) {
      for (final entry in storedAnchors.entries) {
        if (entry.value is Map) {
          _itemAnchors[entry.key.toString()] = Map<String, dynamic>.from(entry.value as Map);
        }
      }
    }
    final activeAnchor = widget.storage.profile?.anchor;
    if (activeAnchor != null && activeAnchor['type'] is String) {
      final type = activeAnchor['type'] as String;
      _itemAnchors[type] = Map<String, dynamic>.from(activeAnchor);
    }
  }

  @override
  void dispose() {
    _otherHormoneController.dispose();
    super.dispose();
  }

  void _saveSetting(String key, dynamic value) {
    widget.storage.saveSetting(key, value);
  }

  Future<void> _pickPregnantDate() async {
    final now = AppClock.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _pregnantDate ?? now,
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
      setState(() => _pregnantDate = picked);
    }
  }

  void _switchToPregnancy() async {
    if (_pregnantDate == null) return;
    
    final profile = widget.storage.profile;
    if (profile == null) return;

    DateTime lastPeriod;
    if (_pregnantCountFrom == 'Conception date') {
      lastPeriod = _pregnantDate!.subtract(const Duration(days: 14));
    } else {
      lastPeriod = _pregnantDate!;
    }

    final updated = profile.copyWith(
      isPregnant: true,
      lastPeriod: lastPeriod,
      pregnancyOutcome: null,
      recoveryStartedAt: null,
    );
    await widget.storage.saveProfile(updated);
    
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => resolveHome(widget.storage.profile, widget.storage)),
        (route) => false,
      );
    }
  }

  void _setPostpartum() async {
    final profile = widget.storage.profile;
    if (profile == null) return;
    await widget.storage.saveProfile(
      profile.copyWith(
        pregnancyOutcome: PregnancyOutcome.postpartum,
        isPregnant: false,
        recoveryStartedAt: AppClock.now(),
      ),
    );
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => resolveHome(widget.storage.profile, widget.storage)),
        (route) => false,
      );
    }
  }

  void _setRecovery() async {
    final profile = widget.storage.profile;
    if (profile == null) return;
    await widget.storage.saveProfile(
      profile.copyWith(
        pregnancyOutcome: PregnancyOutcome.recovery,
        isPregnant: false,
        recoveryStartedAt: AppClock.now(),
      ),
    );
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => resolveHome(widget.storage.profile, widget.storage)),
        (route) => false,
      );
    }
  }

  Future<void> _confirmEndPregnancy({required bool isPostpartum}) async {
    final title = isPostpartum ? "Switch to postpartum tracking?" : "Switch to recovery mode?";
    final body = isPostpartum
        ? "This will switch your dashboard to gentle postpartum tracking. All of your past logs will remain safe and untouched."
        : "This will switch your dashboard to a calm recovery mode, at your pace. All of your past logs will remain safe and untouched.";

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: CircaColors.warmCream,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600, color: CircaColors.ink),
          ),
          content: Text(
            body,
            style: const TextStyle(color: CircaColors.muted, height: 1.45),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel", style: TextStyle(color: CircaColors.muted)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: CircaColors.brandSage,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text("Confirm", style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      if (isPostpartum) {
        _setPostpartum();
      } else {
        _setRecovery();
      }
    }
  }

  void _resumeCycleTracking() async {
    final profile = widget.storage.profile;
    if (profile == null) return;

    final updated = profile.copyWith(
      cycleType: CycleType.periods,
      isPregnant: false,
      pregnancyOutcome: null,
      recoveryStartedAt: null,
      showFertility: false,
    );

    await widget.storage.saveProfile(updated);
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => resolveHome(widget.storage.profile, widget.storage)),
        (route) => false,
      );
    }
  }

  Map<String, dynamic> _getOrCreateItemAnchor(String effectiveItem) {
    final existing = _itemAnchors[effectiveItem];
    if (existing != null) return existing;
    return {
      'type': effectiveItem,
      'date': AppClock.now().toIso8601String(),
      'interval': _defaultIntervalForHormone(effectiveItem),
      'isDefaultInterval': true,
    };
  }

  String _effectiveHormoneName(String option) {
    if (option != 'Other') return option;
    final custom = _otherHormoneController.text.trim();
    return custom.isNotEmpty ? 'Other: $custom' : 'Other';
  }

  Future<void> _pickAnchorDateForItem(UserProfile profile, String effectiveItem) async {
    final itemAnchor = _getOrCreateItemAnchor(effectiveItem);
    final now = AppClock.now();
    final currentStr = itemAnchor['date'] as String?;
    final currentDate = currentStr != null ? DateTime.tryParse(currentStr) : null;
    final picked = await showDatePicker(
      context: context,
      initialDate: currentDate ?? now,
      firstDate: now.subtract(const Duration(days: 365 * 2)),
      lastDate: now.add(const Duration(days: 365)),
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
      final updated = Map<String, dynamic>.from(itemAnchor);
      updated['type'] = effectiveItem;
      updated['date'] = picked.toIso8601String();
      _itemAnchors[effectiveItem] = updated;
      _saveSetting('hormoneAnchors', _itemAnchors);
      if (profile.anchor?['type'] == effectiveItem) {
        await widget.storage.saveProfile(profile.copyWith(anchor: updated));
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _showAnchorIntervalDialogForItem(UserProfile profile, String effectiveItem) async {
    final itemAnchor = _getOrCreateItemAnchor(effectiveItem);
    final currentInterval = (itemAnchor['interval'] as int?) ?? _defaultIntervalForHormone(effectiveItem);
    int selectedInterval = currentInterval.clamp(1, 90);
    final controller = TextEditingController(text: selectedInterval.toString());
    String? errorText;

    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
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
                    "Set how often \"$effectiveItem\" repeats (1–90 days).",
                    style: CircaColors.helpText.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, color: CircaColors.accentDeep),
                        onPressed: () {
                          if (selectedInterval > 1) {
                            setDialogState(() {
                              selectedInterval--;
                              controller.text = selectedInterval.toString();
                              errorText = null;
                            });
                          }
                        },
                      ),
                      Expanded(
                        child: TextField(
                          controller: controller,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          onChanged: (v) {
                            final parsed = int.tryParse(v.trim());
                            setDialogState(() {
                              if (parsed != null && parsed >= 1 && parsed <= 90) {
                                selectedInterval = parsed;
                              }
                              errorText = null;
                            });
                          },
                          decoration: InputDecoration(
                            suffixText: "days",
                            errorText: errorText,
                            filled: true,
                            fillColor: CircaColors.paper,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: CircaColors.line, width: 1.5),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline, color: CircaColors.accentDeep),
                        onPressed: () {
                          if (selectedInterval < 90) {
                            setDialogState(() {
                              selectedInterval++;
                              controller.text = selectedInterval.toString();
                              errorText = null;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                  AnchorShortIntervalNotice(
                    visible: showShortIntervalNotice,
                    onMedicationTrackerTap: () {
                      Navigator.pop(dialogContext);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => MedTrackScreen(storage: widget.storage),
                        ),
                      );
                    },
                  ),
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
                      setDialogState(() => errorText = "Enter 1–90");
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

    if (result != null) {
      final updated = Map<String, dynamic>.from(itemAnchor);
      updated['type'] = effectiveItem;
      updated['interval'] = result;
      updated['isDefaultInterval'] = false;
      _itemAnchors[effectiveItem] = updated;
      _saveSetting('hormoneAnchors', _itemAnchors);
      if (profile.anchor?['type'] == effectiveItem) {
        await widget.storage.saveProfile(profile.copyWith(anchor: updated));
      }
      if (mounted) setState(() {});
    }
  }

  Future<void> _confirmStartPeriodTracking(UserProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: CircaColors.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            "Are you sure?",
            style: TextStyle(fontWeight: FontWeight.w600, color: CircaColors.ink),
          ),
          content: const Text(
            "This will switch you to period tracking. All of your previous logs will be kept intact.",
            style: TextStyle(color: CircaColors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel", style: TextStyle(color: CircaColors.muted)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text(
                "Yes",
                style: TextStyle(color: CircaColors.accentDeep, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      final updated = profile.copyWith(
        cycleType: CycleType.periods,
        isPregnant: false,
        pregnancyOutcome: null,
        lastPeriod: profile.lastPeriod ?? widget.storage.mostRecentPeriodStart,
      );
      await widget.storage.saveProfile(updated);
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => resolveHome(widget.storage.profile, widget.storage)),
          (route) => false,
        );
      }
    }
  }

  List<String> _buildHormonesList() {
    final list = _selectedHormones.where((i) => i != 'Other').toList();
    if (_otherHormoneSelected) {
      final custom = _otherHormoneController.text.trim();
      list.add(custom.isNotEmpty ? 'Other: $custom' : 'Other');
    }
    return list;
  }

  int _defaultIntervalForHormone(String item) {
    switch (item) {
      case "Birth control pill":
      case "Implant / patch":
      case "Hormone replacement therapy (HRT)":
      case "Fertility medication":
        return 28;
      case "Gender-affirming hormone therapy (GAHT)":
      case "Testosterone":
        return 7;
      default:
        return 30;
    }
  }

  bool _isOtherAnchorKey(String? key) {
    return key == 'Other' || (key != null && key.startsWith('Other: '));
  }

  Future<void> _saveHormones(UserProfile profile) async {
    final latestProfile = widget.storage.profile ?? profile;
    final hormones = _buildHormonesList();
    final newEffective = _effectiveHormoneName('Other');

    final oldOtherKey = _itemAnchors.keys
        .where((k) => _isOtherAnchorKey(k) && k != newEffective)
        .firstOrNull;
    if (oldOtherKey != null) {
      final migrated = Map<String, dynamic>.from(_itemAnchors.remove(oldOtherKey)!);
      migrated['type'] = newEffective;
      _itemAnchors[newEffective] = migrated;
      _saveSetting('hormoneAnchors', _itemAnchors);
    }

    Map<String, dynamic>? updatedAnchor = latestProfile.anchor;
    if (updatedAnchor != null && _isOtherAnchorKey(updatedAnchor['type'] as String?)) {
      updatedAnchor = _itemAnchors[newEffective] != null
          ? Map<String, dynamic>.from(_itemAnchors[newEffective]!)
          : (Map<String, dynamic>.from(updatedAnchor)..['type'] = newEffective);
    }

    await widget.storage.saveProfile(
      latestProfile.copyWith(hormones: hormones, anchor: updatedAnchor),
    );
    if (mounted) setState(() {});
  }

  Future<void> _toggleHormone(UserProfile profile, String item) async {
    final wasSelected = _selectedHormones.contains(item);
    setState(() {
      if (wasSelected) {
        _selectedHormones.remove(item);
        if (item == 'Other') _otherHormoneSelected = false;
      } else {
        _selectedHormones.add(item);
        if (item == 'Other') _otherHormoneSelected = true;
      }
    });

    final hormones = _buildHormonesList();
    final effective = _effectiveHormoneName(item);
    Map<String, dynamic>? updatedAnchor = profile.anchor;

    if (!wasSelected) {
      final itemAnchor = _getOrCreateItemAnchor(effective);
      _itemAnchors[effective] = itemAnchor;
      _saveSetting('hormoneAnchors', _itemAnchors);
      updatedAnchor ??= itemAnchor;
    } else if (updatedAnchor != null && updatedAnchor['type'] == effective) {
      if (hormones.isNotEmpty) {
        updatedAnchor = _getOrCreateItemAnchor(hormones.first);
      } else {
        updatedAnchor = null;
      }
    }

    await widget.storage.saveProfile(
      profile.copyWith(hormones: hormones, anchor: updatedAnchor),
    );
    if (mounted) setState(() {});
  }

  Future<void> _setPreferredAnchor(UserProfile profile, String effectiveItem) async {
    final itemAnchor = _getOrCreateItemAnchor(effectiveItem);
    final updatedAnchor = Map<String, dynamic>.from(itemAnchor);
    updatedAnchor['type'] = effectiveItem;
    _itemAnchors[effectiveItem] = updatedAnchor;
    _saveSetting('hormoneAnchors', _itemAnchors);
    await widget.storage.saveProfile(profile.copyWith(anchor: updatedAnchor));
    if (mounted) setState(() {});
  }

  void _showInfoSnackBar(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: CircaColors.ink,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _exportAllLogs() async {
    final payload = {
      'exportedAt': AppClock.now().toIso8601String(),
      'profile': widget.storage.profile?.toJson(),
      'logs': widget.storage.getAllLogs().map((l) => l.toJson()).toList(),
      'medications': widget.storage.getAllMedications().map((m) => m.toJson()).toList(),
      'appointments': widget.storage.getAllAppointments().map((a) => a.toJson()).toList(),
    };
    await Clipboard.setData(ClipboardData(text: jsonEncode(payload)));
    _showInfoSnackBar("Exported your data to clipboard.");
  }

  Future<void> _showDeleteDialog() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: CircaColors.bg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text("Delete everything?", style: TextStyle(fontWeight: FontWeight.w600, color: CircaColors.ink)),
          content: const Text(
            "This permanently erases all your logs, cycles, medications and settings from this device. It can't be undone.",
            style: TextStyle(color: CircaColors.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text("Cancel", style: TextStyle(color: CircaColors.ink, fontWeight: FontWeight.w600)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text("Delete everything", style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600)),
            ),
          ],
        );
      },
    );

    if (result == true) {
      await widget.storage.clearAllData();
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => IntroScreen(storage: widget.storage)),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.storage.profile;
    final showFertility = profile?.showFertility ?? true;
    final isAlreadyPregnant = profile?.isPregnant ?? false;
    final isNonBleedingNonPregnant = profile != null &&
        profile.cycleType == CycleType.noPeriods &&
        !profile.isPregnant &&
        profile.pregnancyOutcome == null;

    return Scaffold(
      backgroundColor: CircaColors.bg,
      appBar: AppBar(
        backgroundColor: CircaColors.bg,
        elevation: 0,
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.5),
          child: Container(color: CircaColors.line, height: 1.5),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: CircaColors.ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: const CircaHeaderLockup(
          title: "Settings",
          logoSize: 17,
          textStyle: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: CircaColors.ink),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. REMINDERS
            Text("REMINDERS", style: CircaColors.eyebrow),
            const SizedBox(height: 12),
            if (!isNonBleedingNonPregnant) ...[
              _buildToggleRow("Next period", _remindNextPeriod, (v) {
                setState(() => _remindNextPeriod = v);
                _saveSetting('remindNextPeriod', v);
              }),
              _buildToggleRow("Fertile days", _remindFertileWindow, (v) {
                setState(() => _remindFertileWindow = v);
                _saveSetting('remindFertileWindow', v);
              }),
            ],
            _buildToggleRow("Medications", _remindMedications, (v) {
              setState(() => _remindMedications = v);
              _saveSetting('remindMedications', v);
            }),
            _buildToggleRow("Appointments", _remindAppointments, (v) {
              setState(() => _remindAppointments = v);
              _saveSetting('remindAppointments', v);
            }, isLast: true),

            // 2. HOME SCREEN
            const SizedBox(height: 32),
            Text("HOME SCREEN", style: CircaColors.eyebrow),
            const SizedBox(height: 12),
            if (!isNonBleedingNonPregnant)
              _buildToggleRow("Fertile Days", showFertility, (v) async {
                if (profile != null) {
                  await widget.storage.saveProfile(profile.copyWith(showFertility: v));
                  if (mounted) setState(() {});
                }
              }),
            _buildPregnancySection(profile, isAlreadyPregnant),
            _buildToggleRow("Peri/Postmenopause", _periPostmenopause, (v) {
              setState(() => _periPostmenopause = v);
              _saveSetting('periPostmenopause', v);
            }),
            if (isNonBleedingNonPregnant)
              _buildToggleRow("Start period tracking", false, (v) {
                if (v) {
                  _confirmStartPeriodTracking(profile);
                }
              }, isLast: true)
            else
              _buildToggleRow("Pause period tracking", _pausePeriodTracking, (v) {
                setState(() => _pausePeriodTracking = v);
                _saveSetting('pausePeriodTracking', v);
              }, isLast: true),

            if (isNonBleedingNonPregnant) ...[
              const SizedBox(height: 32),
              _buildHormonesAndAnchorSection(profile),
            ],

            // 3. PRIVACY AND DISCRETION
            const SizedBox(height: 32),
            Text("PRIVACY AND DISCRETION", style: CircaColors.eyebrow),
            const SizedBox(height: 12),
            _buildToggleRow("App lock/Passcode", _appLockEnabled, (v) async {
              setState(() => _appLockEnabled = v);
              await widget.storage.setAppLockEnabled(v);
            }),
            Material(
              color: CircaColors.paper,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: CircaColors.line, width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.shield_outlined, color: CircaColors.accent),
                title: const Text(
                  "Stealth Mode",
                  style: TextStyle(fontWeight: FontWeight.w500, fontSize: 16, color: CircaColors.ink),
                ),
                trailing: const Icon(Icons.chevron_right, color: CircaColors.muted),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => StealthModeScreen(storage: widget.storage),
                    ),
                  );
                },
              ),
            ),

            // 4. YOUR DATA
            const SizedBox(height: 32),
            Text("YOUR DATA", style: CircaColors.eyebrow),
            const SizedBox(height: 12),
            _buildActionRow("Download all logs", _exportAllLogs),
            _buildActionRow("Restore from backup", () => _showInfoSnackBar("Backup restore is coming soon.")),
            _buildActionRow("Delete my data and start fresh", _showDeleteDialog, isDestructive: true, isLast: true),

            // 5. DONATE
            const SizedBox(height: 32),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: CircaColors.accentSoft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: CircaColors.accentDeep.withValues(alpha: 0.3), width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Help Circa grow", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: CircaColors.accentDeep)),
                  const SizedBox(height: 8),
                  Text(
                    "Circa is, and always will be, completely free. If you'd like to chip in, your donation funds new features, and we'll unlock extra colour themes for you as a thank-you.",
                    style: CircaColors.helpText.copyWith(color: CircaColors.accentDeep.withValues(alpha: 0.8)),
                  ),
                  const SizedBox(height: 16),
                  CircaButton(
                    label: "Donate",
                    onPressed: () => _showInfoSnackBar("Donations are coming soon."),
                  ),
                  const SizedBox(height: 12),
                  CircaButton(
                    label: "Unlock colour themes",
                    isGhost: true,
                    onPressed: () => _showInfoSnackBar("Extra colour themes are coming soon."),
                  ),
                ],
              ),
            ),
            
            // 6. ABOUT & SUPPORT
            const SizedBox(height: 32),
            Text("ABOUT & SUPPORT", style: CircaColors.eyebrow),
            const SizedBox(height: 12),
            _buildActionRow("Privacy Policy", () => _openExternalUrl(_privacyPolicyUrl)),
            _buildActionRow("Support & FAQ", () => _openExternalUrl(_supportUrl), isLast: true),

            const SizedBox(height: 32),
            const Center(
              child: Text(
                "100% free, and always private.\nYour data stays on your device, only ever yours.",
                textAlign: TextAlign.center,
                style: TextStyle(color: CircaColors.muted, fontSize: 13, height: 1.4),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildHormonesAndAnchorSection(UserProfile profile) {
    final currentAnchorType = profile.anchor?['type'] as String?;
    final allOptions = [
      ..._contraceptionOptions,
      ..._hormoneTherapyOptions,
      ..._otherHormoneOptions,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text("CONTRACEPTION & HORMONES", style: CircaColors.eyebrow),
        const SizedBox(height: 12),
        for (int i = 0; i < allOptions.length; i++) ...[
          () {
            final option = allOptions[i];
            final isOn = _selectedHormones.contains(option);
            final effectiveName = _effectiveHormoneName(option);
            final itemAnchor = _getOrCreateItemAnchor(effectiveName);
            final isDefault = currentAnchorType == effectiveName;
            final dateStr = itemAnchor['date'] as String?;
            final interval = (itemAnchor['interval'] as int?) ?? _defaultIntervalForHormone(effectiveName);
            final isLastItem = i == allOptions.length - 1;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildToggleRow(
                  option,
                  isOn,
                  (v) => _toggleHormone(profile, option),
                  isLast: isLastItem && !isOn,
                ),
                if (isOn) ...[
                  if (option == 'Other')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: _otherHormoneController,
                        onChanged: (_) => _saveHormones(profile),
                        decoration: InputDecoration(
                          hintText: "Enter details",
                          hintStyle: const TextStyle(color: CircaColors.muted),
                          filled: true,
                          fillColor: CircaColors.paper,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: CircaColors.line, width: 1.5),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: CircaColors.line, width: 1.5),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: const BorderSide(color: CircaColors.clay, width: 2),
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.only(left: 12, bottom: isLastItem ? 0 : 12),
                    child: Material(
                      color: CircaColors.paper,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: CircaColors.line, width: 1.5),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                        InkWell(
                          onTap: () => _setPreferredAnchor(profile, effectiveName),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              children: [
                                Icon(
                                  isDefault ? Icons.check_box : Icons.check_box_outline_blank,
                                  color: isDefault ? CircaColors.accentDeep : CircaColors.muted,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  "Default",
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: isDefault ? FontWeight.w600 : FontWeight.w500,
                                    color: isDefault ? CircaColors.accentDeep : CircaColors.ink,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(height: 1, color: CircaColors.line),
                        ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                          title: const Text(
                            "Anchor date",
                            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 14, color: CircaColors.ink),
                          ),
                          subtitle: Text(
                            dateStr != null
                                ? DateFormat.yMMMMd().format(DateTime.parse(dateStr))
                                : "Select date",
                            style: CircaColors.helpText.copyWith(fontSize: 12),
                          ),
                          trailing: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "Edit",
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: CircaColors.accentDeep,
                                ),
                              ),
                              SizedBox(width: 2),
                              Icon(Icons.chevron_right, size: 18, color: CircaColors.muted),
                            ],
                          ),
                          onTap: () => _pickAnchorDateForItem(profile, effectiveName),
                        ),
                        const Divider(height: 1, color: CircaColors.line),
                        ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                          title: const Text(
                            "Anchor interval",
                            style: TextStyle(fontWeight: FontWeight.w500, fontSize: 14, color: CircaColors.ink),
                          ),
                          subtitle: Text(
                            "Every $interval ${interval == 1 ? 'day' : 'days'}",
                            style: CircaColors.helpText.copyWith(fontSize: 12),
                          ),
                          trailing: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                "Edit",
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: CircaColors.accentDeep,
                                ),
                              ),
                              SizedBox(width: 2),
                              Icon(Icons.chevron_right, size: 18, color: CircaColors.muted),
                            ],
                          ),
                          onTap: () => _showAnchorIntervalDialogForItem(profile, effectiveName),
                        ),
                      ],
                    ),
                  ),
                  ),
                ],
              ],
            );
          }(),
        ],
      ],
    );
  }

  Widget _buildPregnancySection(UserProfile? profile, bool isAlreadyPregnant) {
    final isPostpartumOrRecovery =
        profile?.pregnancyOutcome == PregnancyOutcome.postpartum ||
        profile?.pregnancyOutcome == PregnancyOutcome.recovery;

    if (isPostpartumOrRecovery) {
      return Column(
        children: [
          _buildToggleRow("Resume period tracking", false, (v) {
            if (v) _resumeCycleTracking();
          }),
          _buildToggleRow("Pregnancy tracking", _isPregnantMode, (v) {
            setState(() => _isPregnantMode = v);
          }),
          if (_isPregnantMode) ...[
            _buildPregnancyForm(),
            const SizedBox(height: 8),
          ],
        ],
      );
    }

    if (isAlreadyPregnant) {
      return Column(
        children: [
          _buildToggleRow("Pregnancy tracking", !_endPregnancyToggled, (v) {
            setState(() => _endPregnancyToggled = !v);
          }),
          if (_endPregnancyToggled) ...[
            const SizedBox(height: 8),
            CircaChoiceCard(
              title: "Baby arrived",
              subtitle: "Move into gentle postpartum tracking",
              onTap: () => _confirmEndPregnancy(isPostpartum: true),
            ),
            const SizedBox(height: 12),
            CircaChoiceCard(
              title: "I'm no longer pregnant",
              subtitle: "We'll switch to a calm recovery mode, at your pace",
              onTap: () => _confirmEndPregnancy(isPostpartum: false),
            ),
            const SizedBox(height: 8),
          ],
        ],
      );
    }

    return Column(
      children: [
        _buildToggleRow("Pregnancy tracking", _isPregnantMode, (v) {
          setState(() => _isPregnantMode = v);
        }),
        if (_isPregnantMode) ...[
          _buildPregnancyForm(),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildPregnancyForm() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: CircaColors.paper,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CircaColors.line, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Count from", style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildSegmentButton("Last period", _pregnantCountFrom == 'Last period', () {
                        setState(() => _pregnantCountFrom = 'Last period');
                      }),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSegmentButton("Conception date", _pregnantCountFrom == 'Conception date', () {
                        setState(() => _pregnantCountFrom = 'Conception date');
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: _pickPregnantDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: CircaColors.bg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: CircaColors.line),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _pregnantDate != null ? DateFormat.yMMMMd().format(_pregnantDate!) : "Select date",
                          style: TextStyle(color: _pregnantDate != null ? CircaColors.ink : CircaColors.muted),
                        ),
                        const Icon(Icons.calendar_today_outlined, size: 20, color: CircaColors.ink),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                CircaButton(
                  label: "Switch to pregnancy mode",
                  onPressed: _pregnantDate != null ? _switchToPregnancy : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      _showInfoSnackBar("Could not open link. Please visit $url");
    }
  }

  Widget _buildToggleRow(String label, bool value, ValueChanged<bool> onChanged, {String? sub, bool isLast = false}) {
    return Container(
      margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CircaColors.line, width: 1.5),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 16, color: CircaColors.ink)),
                if (sub != null) ...[
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: CircaColors.muted, fontSize: 14)),
                ],
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: CircaColors.clay,
            inactiveThumbColor: CircaColors.muted,
            inactiveTrackColor: CircaColors.line,
          ),
        ],
      ),
    );
  }

  Widget _buildActionRow(String title, VoidCallback onTap, {bool isDestructive = false, bool isLast = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: isDestructive ? const Color(0xFFFFF0F0) : CircaColors.paper,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isDestructive ? Colors.redAccent.withValues(alpha: 0.3) : CircaColors.line, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title, 
              style: TextStyle(
                fontWeight: FontWeight.w500, 
                fontSize: 16, 
                color: isDestructive ? Colors.redAccent : CircaColors.ink,
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 16, color: isDestructive ? Colors.redAccent : CircaColors.muted),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentButton(String label, bool isSelected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? CircaColors.accentSoft : CircaColors.paper,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? CircaColors.accent : CircaColors.line),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? CircaColors.accentDeep : CircaColors.ink,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}
