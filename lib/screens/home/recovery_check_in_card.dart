import 'package:flutter/material.dart';
import '../../models/cycle_type.dart';
import '../../models/pregnancy_outcome.dart';
import '../../models/user_profile.dart';
import '../../services/storage_service.dart';
import '../../theme/colors.dart';
import '../../utils/app_clock.dart';
import '../../utils/route_resolver.dart';

/// Returns true when [profile] is in postpartum or recovery mode and at least
/// 30 calendar days have elapsed since [UserProfile.recoveryStartedAt].
bool shouldShowRecoveryCheckIn(UserProfile profile, DateTime today) {
  final isPostpartumOrRecovery =
      profile.pregnancyOutcome == PregnancyOutcome.postpartum ||
      profile.pregnancyOutcome == PregnancyOutcome.recovery;
  if (!isPostpartumOrRecovery) return false;

  final startedAt = profile.recoveryStartedAt;
  if (startedAt == null) return false;

  final startDate = DateTime(startedAt.year, startedAt.month, startedAt.day);
  final currentDate = DateTime(today.year, today.month, today.day);
  return currentDate.difference(startDate).inDays >= 30;
}

/// Calm 1-month check-in card shown on Postpartum and Recovery home screens.
class RecoveryCheckInCard extends StatelessWidget {
  final StorageService storage;
  final UserProfile profile;

  const RecoveryCheckInCard({
    super.key,
    required this.storage,
    required this.profile,
  });

  Future<void> _switchToCycleTracking(BuildContext context) async {
    final updated = profile.copyWith(
      cycleType: CycleType.periods,
      isPregnant: false,
      pregnancyOutcome: null,
      recoveryStartedAt: null,
      showFertility: false,
    );
    await storage.saveProfile(updated);
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => resolveHome(storage.profile, storage)),
        (route) => false,
      );
    }
  }

  Future<void> _snoozeCheckIn() async {
    await storage.saveProfile(
      profile.copyWith(recoveryStartedAt: AppClock.now()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CircaColors.warmCream,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: CircaColors.line, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "GENTLE CHECK-IN",
            style: CircaColors.eyebrow.copyWith(color: CircaColors.brandSage),
          ),
          const SizedBox(height: 8),
          const Text(
            "Ready to switch back to cycle tracking, or would you like more time to recover?",
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: CircaColors.ink,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => _switchToCycleTracking(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: CircaColors.brandSage,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                "Switch to cycle tracking",
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _snoozeCheckIn,
              style: OutlinedButton.styleFrom(
                foregroundColor: CircaColors.brandSage,
                side: const BorderSide(color: CircaColors.line, width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                "Need more time",
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
