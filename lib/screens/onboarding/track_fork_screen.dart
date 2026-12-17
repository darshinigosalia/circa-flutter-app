import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../models/onboarding_data.dart';
import '../../models/cycle_type.dart';
import '../../services/storage_service.dart';
import '../common/components.dart';
import 'date_entry_screen.dart';
import 'intro_screen.dart';
import 'pregnancy_question_screen.dart';

class TrackForkScreen extends StatelessWidget {
  final OnboardingData data;
  final StorageService? storage;

  const TrackForkScreen({super.key, required this.data, this.storage});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CircaColors.warmCream,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 44,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    alignment: Alignment.centerLeft,
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 20,
                      color: CircaColors.ink,
                    ),
                    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => IntroScreen(
                              storage: storage,
                              startAtLastPage: true,
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text("GETTING STARTED", style: CircaColors.eyebrow),
              const SizedBox(height: 12),
              Text("What would you like to track?", style: CircaColors.title),
              const SizedBox(height: 12),
              Text(
                "There's no wrong answer; you can always change this later.",
                style: CircaColors.helpText,
              ),
              const SizedBox(height: 32),
              CircaChoiceCard(
                icon: Icons.event_repeat_outlined,
                title: "I have a menstrual cycle",
                subtitle: "I have a monthly bleed I'd like to follow (even if it is irregular)",
                onTap: () {
                  final newData = data.copyWith(cycleType: CycleType.periods, isPregnant: false);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => DateEntryScreen(data: newData, storage: storage)),
                  );
                },
              ),
              const SizedBox(height: 16),
              CircaChoiceCard(
                icon: Icons.eco_outlined,
                title: "I don't currently have a period",
                subtitle: "Pregnancy, hormones, menopause, or no bleed right now",
                onTap: () {
                  final newData = data.copyWith(cycleType: CycleType.noPeriods);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => PregnancyQuestionScreen(data: newData, storage: storage)),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
