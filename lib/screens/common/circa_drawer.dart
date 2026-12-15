import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../services/storage_service.dart';
import '../../utils/route_resolver.dart';
import 'components.dart';
import '../charts/charts_screen.dart';
import '../track/med_track_screen.dart';
import '../track/track_hub_screen.dart';
import '../settings/settings_screen.dart';
import '../../models/onboarding_data.dart';
import 'package:circa_app/utils/app_clock.dart';

class CircaDrawer extends StatelessWidget {
  final StorageService storage;
  final String activeRoute;

  const CircaDrawer({super.key, required this.storage, this.activeRoute = ''});

  static const Color _drawerBg = Color(0xFFF9F7F2);
  static const Color _activeFill = Color(0xFFE6ECE9);
  static const Color _inactiveText = Color(0xFF2C2C2A);

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: _drawerBg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: 32px left padding aligns the C + dot mark with the nav icons below
            // (16px list padding + 16px pill inner padding = 32px).
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 24, 24, 22),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: const [
                  CircaLogo(
                    size: 20,
                    angle: 0,
                    color: CircaColors.brandSage,
                  ),
                  SizedBox(width: 10),
                  Text(
                    "circa",
                    textHeightBehavior: TextHeightBehavior(
                      applyHeightToFirstAscent: false,
                      applyHeightToLastDescent: false,
                    ),
                    style: TextStyle(
                      fontSize: 19,
                      height: 1.1,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.19,
                      color: CircaColors.brandSage,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: CircaColors.line, height: 1, thickness: 1),
            const SizedBox(height: 12),

            // Navigation items
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _buildItem(
                    context,
                    iconType: _DrawerIconType.home,
                    label: "Home",
                    isActive: activeRoute == 'Home',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                            builder: (_) => resolveHome(storage.profile)),
                        (route) => false,
                      );
                    },
                  ),
                  const SizedBox(height: 4),
                  _buildItem(
                    context,
                    iconType: _DrawerIconType.track,
                    label: "Track",
                    isActive: activeRoute == 'Track',
                    onTap: () {
                      Navigator.pop(context);
                      final profile = storage.profile;
                      if (profile != null) {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => TrackHubScreen(
                              date: AppClock.now(),
                              storage: storage,
                              data: OnboardingData(
                                cycleType: profile.cycleType,
                                isPregnant: profile.isPregnant,
                                lastPeriod: profile.lastPeriod,
                                showFertility: profile.showFertility,
                              ),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 4),
                  _buildItem(
                    context,
                    iconType: _DrawerIconType.charts,
                    label: "Charts",
                    isActive: activeRoute == 'Charts',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => ChartsScreen(storage: storage)),
                      );
                    },
                  ),
                  const SizedBox(height: 4),
                  _buildItem(
                    context,
                    iconType: _DrawerIconType.meds,
                    label: "Medications & appointments",
                    isActive: activeRoute == 'Meds',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => MedTrackScreen(storage: storage)),
                      );
                    },
                  ),
                  const SizedBox(height: 4),
                  _buildItem(
                    context,
                    iconType: _DrawerIconType.settings,
                    label: "Settings",
                    isActive: activeRoute == 'Settings',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => SettingsScreen(storage: storage)),
                      );
                    },
                  ),
                ],
              ),
            ),

            // Footer
            const Divider(color: CircaColors.line, height: 1, thickness: 1),
          ],
        ),
      ),
    );
  }

  Widget _buildItem(
    BuildContext context, {
    required _DrawerIconType iconType,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final Color foreground = isActive ? CircaColors.brandSage : _inactiveText;
    final BorderRadius radius = BorderRadius.circular(14);

    return Material(
      color: isActive ? _activeFill : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        hoverColor: CircaColors.brandSage.withValues(alpha: 0.05),
        highlightColor: CircaColors.brandSage.withValues(alpha: 0.08),
        splashColor: CircaColors.brandSage.withValues(alpha: 0.08),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                _DrawerStrokeIcon(type: iconType, color: foreground),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: isActive ? FontWeight.w500 : FontWeight.w400,
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _DrawerIconType { home, track, charts, meds, settings }

class _DrawerStrokeIcon extends StatelessWidget {
  final _DrawerIconType type;
  final Color color;

  const _DrawerStrokeIcon({required this.type, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 20,
      child: CustomPaint(
        size: const Size(20, 20),
        painter: _DrawerStrokeIconPainter(type: type, color: color),
      ),
    );
  }
}

class _DrawerStrokeIconPainter extends CustomPainter {
  final _DrawerIconType type;
  final Color color;

  const _DrawerStrokeIconPainter({required this.type, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 20.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (type) {
      case _DrawerIconType.home:
        final house = Path()
          ..moveTo(2.75 * s, 8.75 * s)
          ..lineTo(10.0 * s, 2.75 * s)
          ..lineTo(17.25 * s, 8.75 * s)
          ..lineTo(17.25 * s, 16.5 * s)
          ..quadraticBezierTo(17.25 * s, 17.25 * s, 16.5 * s, 17.25 * s)
          ..lineTo(3.5 * s, 17.25 * s)
          ..quadraticBezierTo(2.75 * s, 17.25 * s, 2.75 * s, 16.5 * s)
          ..close();
        canvas.drawPath(house, paint);

        final door = Path()
          ..moveTo(7.75 * s, 17.25 * s)
          ..lineTo(7.75 * s, 11.75 * s)
          ..lineTo(12.25 * s, 11.75 * s)
          ..lineTo(12.25 * s, 17.25 * s);
        canvas.drawPath(door, paint);
        break;

      case _DrawerIconType.track:
        canvas.drawCircle(Offset(10 * s, 10 * s), 7.5 * s, paint);
        canvas.drawLine(Offset(10 * s, 6.75 * s), Offset(10 * s, 13.25 * s), paint);
        canvas.drawLine(Offset(6.75 * s, 10 * s), Offset(13.25 * s, 10 * s), paint);
        break;

      case _DrawerIconType.charts:
        // Three uniform-stroke outlined bars so Charts matches Home and Track weight.
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(2.75 * s, 10.5 * s, 3.25 * s, 6.75 * s),
            Radius.circular(1.0 * s),
          ),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(8.375 * s, 4.0 * s, 3.25 * s, 13.25 * s),
            Radius.circular(1.0 * s),
          ),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(14.0 * s, 7.5 * s, 3.25 * s, 9.75 * s),
            Radius.circular(1.0 * s),
          ),
          paint,
        );
        break;

      case _DrawerIconType.meds:
        // Medical case outline with handle and cross
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(2.75 * s, 6.25 * s, 14.5 * s, 10.75 * s),
            Radius.circular(2.0 * s),
          ),
          paint,
        );
        final handle = Path()
          ..moveTo(7.25 * s, 6.25 * s)
          ..lineTo(7.25 * s, 4.25 * s)
          ..quadraticBezierTo(7.25 * s, 3.25 * s, 8.25 * s, 3.25 * s)
          ..lineTo(11.75 * s, 3.25 * s)
          ..quadraticBezierTo(12.75 * s, 3.25 * s, 12.75 * s, 4.25 * s)
          ..lineTo(12.75 * s, 6.25 * s);
        canvas.drawPath(handle, paint);
        canvas.drawLine(Offset(10 * s, 9.25 * s), Offset(10 * s, 14.0 * s), paint);
        canvas.drawLine(Offset(7.625 * s, 11.625 * s), Offset(12.375 * s, 11.625 * s), paint);
        break;

      case _DrawerIconType.settings:
        // Clean 6-tooth gear outline
        canvas.drawCircle(Offset(10 * s, 10 * s), 2.6 * s, paint);
        final gear = Path();
        const int teeth = 6;
        final double cx = 10 * s;
        final double cy = 10 * s;
        final double innerR = 5.4 * s;
        final double outerR = 7.6 * s;
        for (int i = 0; i < teeth; i++) {
          final double base = (i * 2 * math.pi) / teeth - math.pi / 2;
          final double step = (2 * math.pi) / teeth;
          final double a1 = base - step * 0.22;
          final double a2 = base - step * 0.14;
          final double a3 = base + step * 0.14;
          final double a4 = base + step * 0.22;
          final double a5 = base + step * 0.5;
          final p1 = Offset(cx + innerR * math.cos(a1), cy + innerR * math.sin(a1));
          final p2 = Offset(cx + outerR * math.cos(a2), cy + outerR * math.sin(a2));
          final p3 = Offset(cx + outerR * math.cos(a3), cy + outerR * math.sin(a3));
          final p4 = Offset(cx + innerR * math.cos(a4), cy + innerR * math.sin(a4));
          final p5 = Offset(cx + innerR * math.cos(a5), cy + innerR * math.sin(a5));
          if (i == 0) {
            gear.moveTo(p1.dx, p1.dy);
          } else {
            gear.lineTo(p1.dx, p1.dy);
          }
          gear.lineTo(p2.dx, p2.dy);
          gear.lineTo(p3.dx, p3.dy);
          gear.lineTo(p4.dx, p4.dy);
          gear.lineTo(p5.dx, p5.dy);
        }
        gear.close();
        canvas.drawPath(gear, paint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _DrawerStrokeIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
