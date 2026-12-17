import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../models/onboarding_data.dart';
import '../../services/storage_service.dart';
import '../common/components.dart';
import 'gestation_date_screen.dart';
import 'np_hormones_screen.dart';

class PregnancyQuestionScreen extends StatelessWidget {
  final OnboardingData data;
  final StorageService? storage;

  const PregnancyQuestionScreen({super.key, required this.data, this.storage});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CircaColors.warmCream,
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
              Text("Would you like to include pregnancy tracking?", style: CircaColors.title),
              const SizedBox(height: 12),
              Text(
                "This helps us set up the right dashboard for you.",
                style: CircaColors.helpText,
              ),
              const SizedBox(height: 32),
              CircaChoiceCard(
                iconWidget: const _ConcentricCirclesIcon(),
                title: "Yes, please",
                subtitle: "",
                onTap: () {
                  final newData = data.copyWith(isPregnant: true);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => GestationDateScreen(data: newData, storage: storage)),
                  );
                },
              ),
              const SizedBox(height: 16),
              CircaChoiceCard(
                iconWidget: const _CircleOutlineIcon(),
                title: "No, or not sure",
                subtitle: "",
                onTap: () {
                  final newData = data.copyWith(isPregnant: false);
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => NpHormonesScreen(data: newData, storage: storage)),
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

class _ConcentricCirclesIcon extends StatelessWidget {
  const _ConcentricCirclesIcon();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 26,
      height: 26,
      child: CustomPaint(
        painter: _ConcentricCirclesPainter(),
      ),
    );
  }
}

class _ConcentricCirclesPainter extends CustomPainter {
  const _ConcentricCirclesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringPaint = Paint()
      ..color = CircaColors.brandSage
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final dotPaint = Paint()
      ..color = CircaColors.brandSage
      ..style = PaintingStyle.fill;

    canvas.drawCircle(center, size.width * 0.36, ringPaint);
    canvas.drawCircle(center, size.width * 0.14, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _ConcentricCirclesPainter oldDelegate) => false;
}

class _CircleOutlineIcon extends StatelessWidget {
  const _CircleOutlineIcon();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 26,
      height: 26,
      child: CustomPaint(
        painter: _CircleOutlinePainter(),
      ),
    );
  }
}

class _CircleOutlinePainter extends CustomPainter {
  const _CircleOutlinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringPaint = Paint()
      ..color = CircaColors.brandSage
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawCircle(center, size.width * 0.36, ringPaint);
  }

  @override
  bool shouldRepaint(covariant _CircleOutlinePainter oldDelegate) => false;
}
