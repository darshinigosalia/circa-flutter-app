import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../common/components.dart';
import '../../models/onboarding_data.dart';
import '../../models/user_profile.dart';
import '../../models/cycle_type.dart';
import '../../services/storage_service.dart';
import '../../utils/route_resolver.dart';
import 'track_hub_screen.dart';
import 'package:circa_app/utils/app_clock.dart';

class ForgotPeriodScreen extends StatelessWidget {
  final OnboardingData data;
  final StorageService? storage;

  const ForgotPeriodScreen({super.key, required this.data, this.storage});

  UserProfile _buildUnknownPeriodProfile(StorageService activeStorage) {
    final existingProfile = activeStorage.profile;
    return existingProfile != null
        ? existingProfile.copyWith(
            cycleType: data.cycleType ?? CycleType.periods,
            showFertility: data.showFertility ?? false,
            isPregnant: data.isPregnant ?? false,
            lastPeriod: null,
            pregnancyOutcome: null,
            hasUnknownLastPeriod: true,
          )
        : UserProfile(
            cycleType: data.cycleType ?? CycleType.periods,
            showFertility: data.showFertility ?? false,
            isPregnant: data.isPregnant ?? false,
            lastPeriod: null, // intentionally null
            cycleLengthInDays: 28,
            hasUnknownLastPeriod: true,
          );
  }

  Future<void> _completeOnboarding(BuildContext context) async {
    final activeStorage = storage ?? storageService;
    final profile = _buildUnknownPeriodProfile(activeStorage);

    await activeStorage.seedFromOnboarding(profile);
    if (!context.mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => resolveHome(profile, activeStorage)),
      (route) => false,
    );
  }

  Future<void> _trackSymptom(BuildContext context) async {
    final activeStorage = storage ?? storageService;
    final profile = _buildUnknownPeriodProfile(activeStorage);

    await activeStorage.seedFromOnboarding(profile);
    if (!context.mounted) return;

    final navigator = Navigator.of(context);
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => resolveHome(profile, activeStorage)),
      (route) => false,
    );
    navigator.push(
      MaterialPageRoute(
        builder: (_) => TrackHubScreen(
          date: AppClock.now(),
          data: data,
          storage: activeStorage,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CircaColors.paper,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              Text(
                "No worries at all.",
                style: CircaColors.title.copyWith(fontSize: 24),
              ),
              const SizedBox(height: 24),
              Text(
                "We can start whenever your body is ready.",
                style: TextStyle(color: CircaColors.ink, fontSize: 18),
              ),
              const SizedBox(height: 16),
              Text(
                "Nothing to set up now.\nWe'll be here.",
                style: TextStyle(color: CircaColors.ink, fontSize: 18),
              ),
              const Spacer(),
              CircaButton(
                label: "Track a symptom today",
                onPressed: () => _trackSymptom(context),
              ),
              const SizedBox(height: 12),
              CircaButton(
                label: "Got it",
                isGhost: true,
                onPressed: () => _completeOnboarding(context),
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    "I remember now",
                    style: CircaColors.helpText.copyWith(
                      color: CircaColors.muted,
                      decoration: TextDecoration.underline,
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
