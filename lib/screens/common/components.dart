import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../theme/colors.dart';
import '../../services/storage_service.dart';

class CircaButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isGhost;
  final bool isSelected;
  final Widget? trailing;

  const CircaButton({
    super.key,
    required this.label,
    this.onPressed,
    this.isGhost = false,
    this.isSelected = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final ghostTextColor = isSelected ? CircaColors.ink : CircaColors.muted;
    final ghostBorderColor = isSelected ? CircaColors.ink : CircaColors.line;

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: isGhost ? Colors.transparent : (onPressed == null ? CircaColors.muted : CircaColors.accent),
          foregroundColor: isGhost ? ghostTextColor : Colors.white,
          elevation: 0,
          shadowColor: Colors.transparent,
          disabledBackgroundColor: isGhost ? Colors.transparent : CircaColors.muted.withValues(alpha: 0.3),
          disabledForegroundColor: CircaColors.muted,
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: isGhost 
                ? BorderSide(color: ghostBorderColor, width: isSelected ? 2.0 : 1.5) 
                : BorderSide.none,
          ),
        ).copyWith(
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed) && !isGhost) {
              return CircaColors.accentDeep;
            }
            return null;
          }),
        ),
        onPressed: onPressed,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: Text(
                label,
                style: CircaColors.button.copyWith(
                  color: isGhost ? ghostTextColor : Colors.white,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            if (isSelected || trailing != null)
              Positioned(
                right: 0,
                child: trailing ?? Icon(
                  Icons.check,
                  size: 20,
                  color: isGhost ? ghostTextColor : Colors.white,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CircaChoiceCard extends StatefulWidget {
  final IconData? icon;
  final Widget? iconWidget;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const CircaChoiceCard({
    super.key,
    this.icon,
    this.iconWidget,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  State<CircaChoiceCard> createState() => _CircaChoiceCardState();
}

class _CircaChoiceCardState extends State<CircaChoiceCard> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final isActive = _isHovered || _isPressed;
    
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Semantics(
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) => setState(() => _isPressed = false),
          onTapCancel: () => setState(() => _isPressed = false),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            decoration: BoxDecoration(
              color: isActive ? CircaColors.accentSoft : CircaColors.paper,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isActive ? CircaColors.accent : CircaColors.line,
                width: 1.0,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.iconWidget != null || widget.icon != null) ...[
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: CircaColors.accentSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: widget.iconWidget ??
                        Icon(
                          widget.icon,
                          color: CircaColors.brandSage,
                          size: 24,
                        ),
                  ),
                  const SizedBox(width: 16),
                ],
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          height: 1.25,
                          color: CircaColors.ink,
                        ),
                      ),
                      if (widget.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          widget.subtitle,
                          style: const TextStyle(
                            fontSize: 14,
                            color: CircaColors.muted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: CircaColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CircaLogo extends StatefulWidget {
  final double size;
  final double? angle;
  final Color? color;

  const CircaLogo({super.key, this.size = 22, this.angle, this.color});

  @override
  State<CircaLogo> createState() => _CircaLogoState();
}

class _CircaLogoState extends State<CircaLogo> {
  late double _cumulativeAngle;

  double get _effectiveAngle => widget.angle ?? storageService.computeLogoAngle();

  @override
  void initState() {
    super.initState();
    _cumulativeAngle = _effectiveAngle;
  }

  @override
  void didUpdateWidget(covariant CircaLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextAngle = _effectiveAngle;
    final prevAngle = oldWidget.angle ?? _cumulativeAngle;
    if (nextAngle != prevAngle) {
      final targetMod = ((nextAngle % 360) + 360) % 360;
      final currentMod = ((_cumulativeAngle % 360) + 360) % 360;
      double delta = targetMod - currentMod;
      if (delta > 180) delta -= 360;
      if (delta < -180) delta += 360;
      _cumulativeAngle += delta;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedRotation(
      turns: _cumulativeAngle / 360.0,
      duration: const Duration(milliseconds: 450),
      curve: const Cubic(0.22, 1.0, 0.36, 1.0),
      alignment: Alignment.center,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          size: Size(widget.size, widget.size),
          painter: _CircaLogoPainter(color: widget.color),
        ),
      ),
    );
  }
}

class _CircaLogoPainter extends CustomPainter {
  final Color? color;

  const _CircaLogoPainter({this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100.0;
    
    final arcPaint = Paint()
      ..color = color ?? CircaColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11.0 * scale
      ..strokeCap = StrokeCap.round;

    final dotPaint = Paint()
      ..color = color ?? CircaColors.accent
      ..style = PaintingStyle.fill;

    // Draw arc: radius 32, center 50,50, from roughly 40 degrees (top right) to -40 degrees (bottom right) via the left side
    // In Flutter, drawArc takes a bounding rect.
    final rect = Rect.fromCircle(center: Offset(50 * scale, 50 * scale), radius: 32 * scale);
    
    // startAngle: 74.5, 29.4 -> relative to center 50,50 -> dx: 24.5, dy: -20.6
    // atan2(-20.6, 24.5) = -0.698 rad (~ -40 deg)
    // sweepAngle: we want the large arc via left, so sweep is negative.
    // endAngle: 74.5, 70.6 -> dx: 24.5, dy: 20.6 -> atan2(20.6, 24.5) = +0.698 rad (~ +40 deg)
    // -40 to +40 via left means a sweep of roughly -(360 - 80) = -280 degrees
    canvas.drawArc(rect, -0.698, -4.8869, false, arcPaint);

    canvas.drawCircle(Offset(82 * scale, 50 * scale), 7 * scale, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _CircaLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Center-aligned lockup pairing [CircaLogo] with an adjacent title/wordmark.
class CircaHeaderLockup extends StatelessWidget {
  final String title;
  final double logoSize;
  final double? angle;
  final Color? logoColor;
  final double spacing;
  final TextStyle? textStyle;

  const CircaHeaderLockup({
    super.key,
    required this.title,
    this.logoSize = 17,
    this.angle,
    this.logoColor,
    this.spacing = 8,
    this.textStyle,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = textStyle ??
        const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: CircaColors.ink,
        );
    final effectiveStyle = baseStyle.copyWith(height: baseStyle.height ?? 1.1);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        CircaLogo(size: logoSize, angle: angle, color: logoColor),
        SizedBox(width: spacing),
        Text(
          title,
          textHeightBehavior: const TextHeightBehavior(
            applyHeightToFirstAscent: false,
            applyHeightToLastDescent: false,
          ),
          style: effectiveStyle,
        ),
      ],
    );
  }
}

class CircaCard extends StatelessWidget {
  final String title;
  final String value;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double titleFontSize;
  final double? titleLetterSpacing;
  final double valueFontSize;
  final FontWeight valueFontWeight;
  final int valueMaxLines;
  final double subtitleFontSize;
  final Color? subtitleColor;

  const CircaCard({
    super.key,
    required this.title,
    required this.value,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    this.titleFontSize = 11,
    this.titleLetterSpacing = 0.4,
    this.valueFontSize = 17,
    this.valueFontWeight = FontWeight.w600,
    this.valueMaxLines = 1,
    this.subtitleFontSize = 12,
    this.subtitleColor,
  });

  @override
  Widget build(BuildContext context) {
    final titleText = Text(
      title.toUpperCase(),
      style: CircaColors.eyebrow.copyWith(
        fontSize: titleFontSize,
        letterSpacing: titleLetterSpacing,
      ),
      textAlign: TextAlign.center,
      maxLines: 1,
      softWrap: false,
    );

    final valueText = Text(
      value,
      style: TextStyle(
        fontWeight: valueFontWeight,
        fontSize: valueFontSize,
        color: CircaColors.ink,
      ),
      textAlign: TextAlign.center,
      maxLines: valueMaxLines,
      softWrap: valueMaxLines > 1,
      overflow: TextOverflow.ellipsis,
    );

    Widget content = Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: CircaColors.paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CircaColors.line, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Expanded(child: titleText),
              if (trailing != null) trailing!,
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: valueText,
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: CircaColors.helpText.copyWith(
                fontSize: subtitleFontSize,
                color: subtitleColor ?? const Color(0xFF6E736C),
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: content,
      );
    }
    return content;
  }
}

class AnchorShortIntervalNotice extends StatefulWidget {
  final bool visible;
  final VoidCallback? onMedicationTrackerTap;

  const AnchorShortIntervalNotice({
    super.key,
    required this.visible,
    this.onMedicationTrackerTap,
  });

  @override
  State<AnchorShortIntervalNotice> createState() => _AnchorShortIntervalNoticeState();
}

class _AnchorShortIntervalNoticeState extends State<AnchorShortIntervalNotice> {
  TapGestureRecognizer? _tapRecognizer;

  @override
  void initState() {
    super.initState();
    _syncRecognizer();
  }

  @override
  void didUpdateWidget(covariant AnchorShortIntervalNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.onMedicationTrackerTap != widget.onMedicationTrackerTap) {
      _syncRecognizer();
    }
  }

  void _syncRecognizer() {
    _tapRecognizer?.dispose();
    if (widget.onMedicationTrackerTap != null) {
      _tapRecognizer = TapGestureRecognizer()..onTap = widget.onMedicationTrackerTap;
    } else {
      _tapRecognizer = null;
    }
  }

  @override
  void dispose() {
    _tapRecognizer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const textColor = Color(0xFF3B5247);
    final baseStyle = TextStyle(
      fontSize: 13,
      height: 1.4,
      color: textColor,
    );

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: widget.visible
          ? Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: textColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: textColor.withValues(alpha: 0.22), width: 1),
              ),
              child: Text.rich(
                TextSpan(
                  style: baseStyle,
                  children: [
                    const TextSpan(
                      text:
                          "Intervals shorter than 7 days may make cycle trends harder to read. For recurring medications (e.g. daily or 3 days a week), consider adding them to the ",
                    ),
                    TextSpan(
                      text: "Medication Tracker",
                      style: widget.onMedicationTrackerTap != null
                          ? baseStyle.copyWith(
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              decorationColor: textColor,
                            )
                          : baseStyle,
                      recognizer: _tapRecognizer,
                    ),
                    const TextSpan(text: " instead."),
                  ],
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

