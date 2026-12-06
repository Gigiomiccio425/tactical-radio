import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';

class VuMeter extends StatelessWidget {
  const VuMeter({
    super.key,
    required this.level,
    required this.transmitting,
    required this.receiving,
  });

  final ValueListenable<double> level;
  final bool transmitting;
  final bool receiving;

  @override
  Widget build(BuildContext context) {
    final activeColor = transmitting
        ? TacColors.primary
        : receiving
            ? TacColors.blue
            : TacColors.primaryDim;
    return Row(
      children: [
        SizedBox(
          width: 26,
          child: Text(
            transmitting ? 'TX' : receiving ? 'RX' : 'SIG',
            style: TacType.mono(
              size: 9,
              weight: FontWeight.w700,
              color: activeColor,
              letterSpacing: 1,
            ),
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 36,
            child: ValueListenableBuilder<double>(
              valueListenable: level,
              builder: (context, value, _) {
                return CustomPaint(
                  painter: _VuPainter(
                    level: transmitting || receiving ? value : 0,
                    color: activeColor,
                    idle: !transmitting && !receiving,
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 46,
          child: Text(
            transmitting
                ? 'ON AIR'
                : receiving
                    ? 'RICEZ.'
                    : 'STANDBY',
            textAlign: TextAlign.right,
            style: TacType.mono(
              size: 8,
              color: activeColor,
              letterSpacing: 0.8,
            ),
          ),
        ),
      ],
    );
  }
}

class _VuPainter extends CustomPainter {
  const _VuPainter({
    required this.level,
    required this.color,
    required this.idle,
  });

  final double level;
  final Color color;
  final bool idle;

  @override
  void paint(Canvas canvas, Size size) {
    const barCount = 34;
    const gap = 2.0;
    final barWidth = (size.width - gap * (barCount - 1)) / barCount;
    final activeBars = idle
        ? 2
        : (level.clamp(0.0, 1.0) * barCount * 1.15).round().clamp(2, barCount);
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < barCount; i++) {
      final fraction = i / barCount;
      final height = size.height * (0.38 + 0.62 * (0.45 + 0.55 * (1 - fraction * 0.35)));
      final left = i * (barWidth + gap);
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, (size.height - height) / 2, barWidth, height),
        const Radius.circular(0.5),
      );
      if (i < activeBars) {
        final barColor = fraction > 0.86
            ? TacColors.red
            : fraction > 0.7
                ? TacColors.amber
                : color;
        paint.color = barColor.withValues(alpha: 0.9);
      } else {
        paint.color = TacColors.line.withValues(alpha: 0.8);
      }
      canvas.drawRRect(rect, paint);
    }

    final tickPaint = Paint()
      ..color = TacColors.muted.withValues(alpha: 0.35)
      ..strokeWidth = 0.7;
    for (var i = 1; i < 4; i++) {
      final x = size.width * i / 4;
      canvas.drawLine(Offset(x, size.height), Offset(x, size.height - 3), tickPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _VuPainter oldDelegate) {
    return oldDelegate.level != level ||
        oldDelegate.color != color ||
        oldDelegate.idle != idle;
  }
}
