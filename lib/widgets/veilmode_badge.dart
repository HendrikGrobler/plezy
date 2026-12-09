import 'package:flutter/material.dart';

import '../services/settings_service.dart';
import 'settings_builder.dart';

/// Crisp vector renderer of the VeilMode parted-curtain logo mark.
class VeilModeLogoMark extends StatelessWidget {
  final double size;
  final double opacity;

  const VeilModeLogoMark({
    super.key,
    required this.size,
    this.opacity = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _VeilModeLogoPainter(opacity: opacity),
      ),
    );
  }
}

class _VeilModeLogoPainter extends CustomPainter {
  final double opacity;

  const _VeilModeLogoPainter({required this.opacity});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final leftPaint = Paint()
      ..color = const Color(0xFFF4EFE6).withValues(alpha: opacity)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final rightPaint = Paint()
      ..color = const Color(0xFFEAB163).withValues(alpha: opacity)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Left cream veil
    final leftPath = Path()
      ..moveTo(w * 0.06, h * 0.04)
      ..lineTo(w * 0.42, h * 0.17)
      ..cubicTo(w * 0.48, h * 0.31, w * 0.45, h * 0.47, w * 0.36, h * 0.63)
      ..cubicTo(w * 0.30, h * 0.75, w * 0.27, h * 0.84, w * 0.27, h * 0.91)
      ..lineTo(w * 0.06, h * 0.96)
      ..close();

    // Right amber veil
    final rightPath = Path()
      ..moveTo(w * 0.94, h * 0.04)
      ..lineTo(w * 0.56, h * 0.17)
      ..cubicTo(w * 0.53, h * 0.30, w * 0.56, h * 0.43, w * 0.61, h * 0.57)
      ..cubicTo(w * 0.65, h * 0.70, w * 0.66, h * 0.81, w * 0.63, h * 0.92)
      ..lineTo(w * 0.94, h * 0.96)
      ..close();

    canvas.drawPath(leftPath, leftPaint);
    canvas.drawPath(rightPath, rightPaint);
  }

  @override
  bool shouldRepaint(_VeilModeLogoPainter oldDelegate) => oldDelegate.opacity != opacity;
}

/// Subtle, non-interactive VeilMode logo pinned to the bottom-left of the
/// navigation rail (strictly within the collapsed sidebar width).
class VeilModeBadge extends StatelessWidget {
  final double maxWidth;

  const VeilModeBadge({super.key, required this.maxWidth});

  @override
  Widget build(BuildContext context) {
    final compact = maxWidth <= 56;
    return SettingValueBuilder<bool>(
      pref: SettingsService.famvidFilterEnabled,
      builder: (context, enabled, _) {
        final logoOpacity = enabled ? 0.88 : 0.30;
        return IgnorePointer(
          child: SizedBox(
            width: maxWidth,
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 12),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    VeilModeLogoMark(
                      size: compact ? 24 : 28,
                      opacity: logoOpacity,
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 3),
                      Text(
                        'VeilMode',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.fade,
                        style: TextStyle(
                          color: const Color(0xFFF4EFE6).withValues(alpha: enabled ? 0.72 : 0.30),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                          height: 1.1,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
