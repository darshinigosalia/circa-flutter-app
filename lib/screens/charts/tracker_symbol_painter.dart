import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'chart_tracker_models.dart';

/// Renders a dedicated, high-contrast vector glyph for each [TrackerSymbolShape].
class TrackerSymbolWidget extends StatelessWidget {
  final TrackerSymbolShape shape;
  final Color color;
  final double size;

  const TrackerSymbolWidget({
    super.key,
    required this.shape,
    required this.color,
    this.size = 18,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _TrackerSymbolPainter(shape: shape, color: color),
      ),
    );
  }
}

class _TrackerSymbolPainter extends CustomPainter {
  final TrackerSymbolShape shape;
  final Color color;

  const _TrackerSymbolPainter({required this.shape, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;
    final r = math.min(w, h) * 0.42;

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.6, size.width * 0.1)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    switch (shape) {
      case TrackerSymbolShape.bleedingFlow:
        // Solid teardrop droplet
        final path = Path()
          ..moveTo(cx, cy - r * 1.05)
          ..quadraticBezierTo(cx + r * 0.95, cy + r * 0.15, cx, cy + r * 0.95)
          ..quadraticBezierTo(cx - r * 0.95, cy + r * 0.15, cx, cy - r * 1.05)
          ..close();
        canvas.drawPath(path, fill);
        break;

      case TrackerSymbolShape.discharge:
        // Hollow droplet with horizontal wave
        final path = Path()
          ..moveTo(cx, cy - r * 1.0)
          ..quadraticBezierTo(cx + r * 0.85, cy + r * 0.15, cx, cy + r * 0.9)
          ..quadraticBezierTo(cx - r * 0.85, cy + r * 0.15, cx, cy - r * 1.0)
          ..close();
        canvas.drawPath(path, stroke);
        canvas.drawLine(
          Offset(cx - r * 0.32, cy + r * 0.28),
          Offset(cx + r * 0.32, cy + r * 0.28),
          stroke,
        );
        break;

      case TrackerSymbolShape.cramps:
        // Sharp zigzag bolt
        final path = Path()
          ..moveTo(cx - r * 0.75, cy - r * 0.2)
          ..lineTo(cx - r * 0.2, cy + r * 0.55)
          ..lineTo(cx + r * 0.2, cy - r * 0.55)
          ..lineTo(cx + r * 0.75, cy + r * 0.2);
        canvas.drawPath(path, stroke);
        break;

      case TrackerSymbolShape.fatigue:
        // Half-filled lower crescent / heavy-lid arc
        canvas.drawCircle(Offset(cx, cy), r * 0.85, stroke);
        final half = Path()
          ..addArc(
            Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.85),
            0,
            math.pi,
          )
          ..close();
        canvas.drawPath(half, fill);
        break;

      case TrackerSymbolShape.headaches:
        // Radiating starburst around center dot
        canvas.drawCircle(Offset(cx, cy), r * 0.26, fill);
        for (int i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          canvas.drawLine(
            Offset(cx + math.cos(a) * r * 0.48, cy + math.sin(a) * r * 0.48),
            Offset(cx + math.cos(a) * r * 0.95, cy + math.sin(a) * r * 0.95),
            stroke,
          );
        }
        break;

      case TrackerSymbolShape.bloating:
        // Concentric expanding rings
        canvas.drawCircle(Offset(cx, cy), r * 0.92, stroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.42, stroke);
        break;

      case TrackerSymbolShape.breastTenderness:
        // Twin soft arcs (paired petals)
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx - r * 0.25, cy), radius: r * 0.55),
          math.pi * 0.5,
          math.pi,
          false,
          stroke,
        );
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx + r * 0.25, cy), radius: r * 0.55),
          -math.pi * 0.5,
          math.pi,
          false,
          stroke,
        );
        canvas.drawCircle(Offset(cx, cy), r * 0.16, fill);
        break;

      case TrackerSymbolShape.nausea:
        // Spiral swirl
        final spiral = Path();
        const steps = 28;
        for (int i = 0; i <= steps; i++) {
          final t = i / steps;
          final angle = t * math.pi * 3.0;
          final rad = r * 0.92 * t;
          final px = cx + math.cos(angle) * rad;
          final py = cy + math.sin(angle) * rad;
          if (i == 0) {
            spiral.moveTo(px, py);
          } else {
            spiral.lineTo(px, py);
          }
        }
        canvas.drawPath(spiral, stroke);
        break;

      case TrackerSymbolShape.skinAcne:
        // Triad of dots in triangle formation
        final dotR = math.max(1.6, r * 0.22);
        canvas.drawCircle(Offset(cx, cy - r * 0.55), dotR, fill);
        canvas.drawCircle(Offset(cx - r * 0.52, cy + r * 0.42), dotR, fill);
        canvas.drawCircle(Offset(cx + r * 0.52, cy + r * 0.42), dotR, fill);
        break;

      case TrackerSymbolShape.moodChanges:
        // Vertical split circle (half filled)
        canvas.drawCircle(Offset(cx, cy), r * 0.85, stroke);
        final leftHalf = Path()
          ..addArc(
            Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.85),
            math.pi / 2,
            math.pi,
          )
          ..close();
        canvas.drawPath(leftHalf, fill);
        break;

      case TrackerSymbolShape.sleep:
        // Crescent moon
        final moon = Path()
          ..moveTo(cx + r * 0.35, cy - r * 0.8)
          ..quadraticBezierTo(
              cx - r * 0.85, cy - r * 0.35, cx - r * 0.2, cy + r * 0.8)
          ..quadraticBezierTo(
              cx + r * 0.55, cy + r * 0.85, cx + r * 0.7, cy + r * 0.35)
          ..quadraticBezierTo(
              cx - r * 0.15, cy + r * 0.2, cx + r * 0.35, cy - r * 0.8)
          ..close();
        canvas.drawPath(moon, fill);
        break;

      case TrackerSymbolShape.libido:
        // Solid diamond
        final diamond = Path()
          ..moveTo(cx, cy - r * 0.95)
          ..lineTo(cx + r * 0.8, cy)
          ..lineTo(cx, cy + r * 0.95)
          ..lineTo(cx - r * 0.8, cy)
          ..close();
        canvas.drawPath(diamond, fill);
        break;

      case TrackerSymbolShape.appetite:
        // Bowl arc with lid line
        canvas.drawArc(
          Rect.fromCircle(center: Offset(cx, cy - r * 0.1), radius: r * 0.82),
          0,
          math.pi,
          false,
          stroke,
        );
        canvas.drawLine(
          Offset(cx - r * 0.85, cy - r * 0.1),
          Offset(cx + r * 0.85, cy - r * 0.1),
          stroke,
        );
        canvas.drawLine(
          Offset(cx - r * 0.4, cy + r * 0.85),
          Offset(cx + r * 0.4, cy + r * 0.85),
          stroke,
        );
        break;

      case TrackerSymbolShape.pain:
        // Sharp 4-point star / asterisk
        canvas.drawLine(Offset(cx, cy - r), Offset(cx, cy + r), stroke);
        canvas.drawLine(Offset(cx - r, cy), Offset(cx + r, cy), stroke);
        canvas.drawLine(
          Offset(cx - r * 0.65, cy - r * 0.65),
          Offset(cx + r * 0.65, cy + r * 0.65),
          stroke,
        );
        canvas.drawLine(
          Offset(cx + r * 0.65, cy - r * 0.65),
          Offset(cx - r * 0.65, cy + r * 0.65),
          stroke,
        );
        break;

      case TrackerSymbolShape.energy:
        // Upward double chevron
        final chev = Path()
          ..moveTo(cx - r * 0.65, cy + r * 0.1)
          ..lineTo(cx, cy - r * 0.75)
          ..lineTo(cx + r * 0.65, cy + r * 0.1)
          ..moveTo(cx - r * 0.65, cy + r * 0.65)
          ..lineTo(cx, cy - r * 0.2)
          ..lineTo(cx + r * 0.65, cy + r * 0.65);
        canvas.drawPath(chev, stroke);
        break;

      case TrackerSymbolShape.basalBodyTemp:
        // Thermometer stem + bulb
        canvas.drawLine(
          Offset(cx, cy - r * 0.9),
          Offset(cx, cy + r * 0.35),
          stroke,
        );
        canvas.drawCircle(Offset(cx, cy + r * 0.58), r * 0.36, fill);
        canvas.drawLine(
          Offset(cx + r * 0.35, cy - r * 0.5),
          Offset(cx + r * 0.65, cy - r * 0.5),
          stroke,
        );
        canvas.drawLine(
          Offset(cx + r * 0.35, cy - r * 0.1),
          Offset(cx + r * 0.65, cy - r * 0.1),
          stroke,
        );
        break;

      case TrackerSymbolShape.intercourse:
        // Two interlocking rings
        canvas.drawCircle(Offset(cx - r * 0.32, cy), r * 0.52, stroke);
        canvas.drawCircle(Offset(cx + r * 0.32, cy), r * 0.52, stroke);
        break;

      case TrackerSymbolShape.contraceptionIud:
        // T-shape glyph
        canvas.drawLine(
          Offset(cx - r * 0.75, cy - r * 0.55),
          Offset(cx + r * 0.75, cy - r * 0.55),
          stroke,
        );
        canvas.drawLine(
          Offset(cx, cy - r * 0.55),
          Offset(cx, cy + r * 0.78),
          stroke,
        );
        canvas.drawCircle(Offset(cx, cy + r * 0.82), r * 0.16, fill);
        break;

      case TrackerSymbolShape.customLogsNotes:
        // Rounded note square with horizontal lines
        final rect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, cy), width: r * 1.65, height: r * 1.65),
          Radius.circular(r * 0.3),
        );
        canvas.drawRRect(rect, stroke);
        canvas.drawLine(
          Offset(cx - r * 0.4, cy - r * 0.25),
          Offset(cx + r * 0.4, cy - r * 0.25),
          stroke,
        );
        canvas.drawLine(
          Offset(cx - r * 0.4, cy + r * 0.22),
          Offset(cx + r * 0.25, cy + r * 0.22),
          stroke,
        );
        break;

      case TrackerSymbolShape.feeding:
        // Heart-drop / feeding glyph (Pregnancy mode only)
        final heart = Path()
          ..moveTo(cx, cy + r * 0.82)
          ..cubicTo(
            cx - r * 1.15,
            cy + r * 0.1,
            cx - r * 0.9,
            cy - r * 0.95,
            cx,
            cy - r * 0.32,
          )
          ..cubicTo(
            cx + r * 0.9,
            cy - r * 0.95,
            cx + r * 1.15,
            cy + r * 0.1,
            cx,
            cy + r * 0.82,
          )
          ..close();
        canvas.drawPath(heart, fill);
        break;

      case TrackerSymbolShape.menopausePlaceholder:
        // Dashed / radiant hexagon placeholder
        final hex = Path();
        for (int i = 0; i < 6; i++) {
          final a = i * math.pi / 3 - math.pi / 6;
          final px = cx + math.cos(a) * r * 0.85;
          final py = cy + math.sin(a) * r * 0.85;
          if (i == 0) {
            hex.moveTo(px, py);
          } else {
            hex.lineTo(px, py);
          }
        }
        hex.close();
        canvas.drawPath(hex, stroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.22, fill);
        break;

      case TrackerSymbolShape.hormonePill:
        // Minimalist tilted capsule with center divider
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(-math.pi / 4);
        final capsule = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: r * 1.6, height: r * 0.85),
          Radius.circular(r * 0.425),
        );
        canvas.drawRRect(capsule, stroke);
        canvas.drawLine(
          Offset(0, -r * 0.42),
          Offset(0, r * 0.42),
          stroke,
        );
        canvas.restore();
        break;

      case TrackerSymbolShape.hormoneIud:
        // Minimalist T-shape anchor glyph
        canvas.drawLine(
          Offset(cx - r * 0.72, cy - r * 0.55),
          Offset(cx + r * 0.72, cy - r * 0.55),
          stroke,
        );
        canvas.drawLine(
          Offset(cx, cy - r * 0.55),
          Offset(cx, cy + r * 0.72),
          stroke,
        );
        canvas.drawCircle(Offset(cx, cy + r * 0.78), r * 0.16, fill);
        break;

      case TrackerSymbolShape.hormonePatch:
        // Minimalist rounded patch square with centered dot
        final patchRect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(cx, cy), width: r * 1.5, height: r * 1.5),
          Radius.circular(r * 0.32),
        );
        canvas.drawRRect(patchRect, stroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.24, fill);
        break;

      case TrackerSymbolShape.hormoneGaht:
        // Minimalist balanced diamond with horizontal equilibrium bar
        final diamond = Path()
          ..moveTo(cx, cy - r * 0.92)
          ..lineTo(cx + r * 0.88, cy)
          ..lineTo(cx, cy + r * 0.92)
          ..lineTo(cx - r * 0.88, cy)
          ..close();
        canvas.drawPath(diamond, stroke);
        canvas.drawLine(
          Offset(cx - r * 0.42, cy),
          Offset(cx + r * 0.42, cy),
          stroke,
        );
        break;

      case TrackerSymbolShape.hormoneTestosterone:
        // Minimalist geometric octagon with centered dot
        final oct = Path();
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4 + math.pi / 8;
          final px = cx + math.cos(a) * r * 0.88;
          final py = cy + math.sin(a) * r * 0.88;
          if (i == 0) {
            oct.moveTo(px, py);
          } else {
            oct.lineTo(px, py);
          }
        }
        oct.close();
        canvas.drawPath(oct, stroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.22, fill);
        break;

      case TrackerSymbolShape.hormoneHrt:
        // Minimalist balanced dual arcs
        final arcRect = Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.82);
        canvas.drawArc(arcRect, -math.pi * 0.35, math.pi * 0.7, false, stroke);
        canvas.drawArc(arcRect, math.pi * 0.65, math.pi * 0.7, false, stroke);
        canvas.drawCircle(Offset(cx, cy), r * 0.2, fill);
        break;

      case TrackerSymbolShape.hormoneFertility:
        // Minimalist 3-dot equilateral triad
        final top = Offset(cx, cy - r * 0.65);
        final left = Offset(cx - r * 0.6, cy + r * 0.48);
        final right = Offset(cx + r * 0.6, cy + r * 0.48);
        canvas.drawCircle(top, r * 0.24, fill);
        canvas.drawCircle(left, r * 0.24, fill);
        canvas.drawCircle(right, r * 0.24, fill);
        break;

      case TrackerSymbolShape.hormoneOther:
        // Minimalist 4-point geometric star / plus-diamond
        final star = Path()
          ..moveTo(cx, cy - r * 0.92)
          ..quadraticBezierTo(cx, cy, cx + r * 0.92, cy)
          ..quadraticBezierTo(cx, cy, cx, cy + r * 0.92)
          ..quadraticBezierTo(cx, cy, cx - r * 0.92, cy)
          ..quadraticBezierTo(cx, cy, cx, cy - r * 0.92)
          ..close();
        canvas.drawPath(star, stroke);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _TrackerSymbolPainter oldDelegate) =>
      oldDelegate.shape != shape || oldDelegate.color != color;
}
