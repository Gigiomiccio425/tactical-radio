import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// S-meter analogico: scala stampata, lancetta rossa che segue il livello
/// audio e lettura in unità S, come sul frontale di una radio vera.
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

  Color get _accent => transmitting
      ? TacColors.primary
      : receiving
      ? TacColors.blue
      : TacColors.primaryDim;

  String _readout(double value) {
    if (!transmitting && !receiving) {
      return '—';
    }
    if (value >= 0.92) {
      return '+20';
    }
    if (value >= 0.80) {
      return '+10';
    }
    final s = (value * 9).ceil().clamp(1, 9);
    return 'S$s';
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent;
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 5, 9, 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF223028), Color(0xFF0C140F)],
        ),
        border: Border.all(color: const Color(0xFF3E5145)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  transmitting
                      ? 'TX'
                      : receiving
                      ? 'RX'
                      : 'SIG',
                  style: TacType.mono(
                    size: 9,
                    weight: FontWeight.w700,
                    color: accent,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  transmitting
                      ? 'ON AIR'
                      : receiving
                      ? 'RICEZ.'
                      : 'STBY',
                  style: TacType.mono(
                    size: 5.6,
                    color: TacColors.dim,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 44,
              child: ValueListenableBuilder<double>(
                valueListenable: level,
                builder: (context, value, _) {
                  final live = transmitting || receiving;
                  return CustomPaint(
                    painter: _SMeterPainter(
                      level: live ? value : 0,
                      color: accent,
                      live: live,
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(width: 7),
          SizedBox(
            width: 32,
            child: ValueListenableBuilder<double>(
              valueListenable: level,
              builder: (context, value, _) {
                return Text(
                  _readout(value),
                  textAlign: TextAlign.right,
                  style: TacType.mono(
                    size: 13,
                    weight: FontWeight.w700,
                    color: transmitting || receiving
                        ? TacColors.amber
                        : TacColors.dim,
                    letterSpacing: 0.2,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SMeterPainter extends CustomPainter {
  const _SMeterPainter({
    required this.level,
    required this.color,
    required this.live,
  });

  final double level;
  final Color color;
  final bool live;

  static const double _start = math.pi * 1.14;
  static const double _sweep = math.pi * 0.72;

  @override
  void paint(Canvas canvas, Size size) {
    final face = Offset.zero & size;
    canvas.drawRect(
      face,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF08130C), Color(0xFF0D1B11)],
        ).createShader(face),
    );

    final center = Offset(size.width / 2, size.height * 0.95);
    final radius = math.min(size.width * 0.47, size.height * 0.86);

    // Scala graduata.
    const ticks = 40;
    for (var i = 0; i <= ticks; i++) {
      final t = i / ticks;
      final angle = _start + _sweep * t;
      final major = i % 5 == 0;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final outer = center + direction * radius;
      final inner = center + direction * (radius - (major ? 7 : 3.5));
      final hot = t > 0.86;
      canvas.drawLine(
        inner,
        outer,
        Paint()
          ..color = hot
              ? TacColors.red.withValues(alpha: 0.85)
              : major
              ? TacColors.muted.withValues(alpha: 0.85)
              : TacColors.muted.withValues(alpha: 0.35)
          ..strokeWidth = major ? 1.1 : 0.7,
      );
    }

    // Numeri della scala.
    for (var i = 0; i <= 4; i++) {
      final t = i / 4;
      final angle = _start + _sweep * t;
      final position =
          center + Offset(math.cos(angle), math.sin(angle)) * (radius - 14);
      _label(
        canvas,
        '${i == 4 ? '+20' : i * 2 + 1}',
        position,
        color: i == 4 ? TacColors.red : TacColors.muted,
      );
    }
    _label(
      canvas,
      'S-METER',
      Offset(size.width / 2, size.height - 6),
      color: TacColors.dim.withValues(alpha: 0.8),
      size: 5.5,
    );

    // Lancetta.
    final value = level.clamp(0.0, 1.0);
    final angle = _start + _sweep * value;
    final tip =
        center + Offset(math.cos(angle), math.sin(angle)) * (radius - 3);
    canvas.drawLine(
      center,
      tip,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawLine(
      center,
      tip,
      Paint()
        ..color = live ? TacColors.red : TacColors.dim
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );

    // Perno.
    canvas.drawCircle(center, 2.8, Paint()..color = const Color(0xFF4A5B4E));
    canvas.drawCircle(center, 1.2, Paint()..color = TacColors.bgDeep);

    // Lucido del vetro.
    canvas.drawRect(
      face,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white.withValues(alpha: 0.045), Colors.transparent],
        ).createShader(face),
    );
  }

  void _label(
    Canvas canvas,
    String text,
    Offset position, {
    required Color color,
    double size = 6.5,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TacType.mono(
          size: size,
          weight: FontWeight.w700,
          color: color,
          letterSpacing: 0.2,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(position.dx - painter.width / 2, position.dy - painter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _SMeterPainter oldDelegate) {
    return oldDelegate.level != level ||
        oldDelegate.color != color ||
        oldDelegate.live != live;
  }
}
