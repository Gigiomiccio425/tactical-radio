import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

/// Manopola rotativa dell'apparato: si trascina in verticale a scatti, come il
/// selettore canali di una radio da campo, e si tocca per aprire il selettore.
class RadioKnob extends StatefulWidget {
  const RadioKnob({
    super.key,
    required this.label,
    required this.readout,
    required this.position,
    required this.color,
    this.size = 64,
    this.enabled = true,
    this.onStep,
    this.onTap,
  });

  final String label;
  final String readout;

  /// Posizione dell'indice, da 0 (tutto a sinistra) a 1 (tutto a destra).
  final double position;
  final Color color;
  final double size;
  final bool enabled;
  final ValueChanged<int>? onStep;
  final VoidCallback? onTap;

  @override
  State<RadioKnob> createState() => _RadioKnobState();
}

class _RadioKnobState extends State<RadioKnob> {
  static const double _detent = 18;
  double _drag = 0;

  void _step(int delta) {
    if (!widget.enabled) {
      return;
    }
    HapticFeedback.selectionClick();
    widget.onStep?.call(delta);
  }

  @override
  Widget build(BuildContext context) {
    final position = widget.position.clamp(0.0, 1.0).toDouble();
    final angle = (-1 + position * 2) * 2.35;

    return Semantics(
      label: '${widget.label} ${widget.readout}',
      button: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.label,
            style: TacType.label(size: 6.5, letterSpacing: 1.4),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? widget.onTap : null,
            onVerticalDragStart: (_) => _drag = 0,
            onVerticalDragUpdate: (details) {
              _drag += details.delta.dy;
              while (_drag <= -_detent) {
                _drag += _detent;
                _step(1);
              }
              while (_drag >= _detent) {
                _drag -= _detent;
                _step(-1);
              }
            },
            child: SizedBox(
              width: widget.size + 4,
              height: widget.size + 4,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: widget.size,
                    height: widget.size,
                    child: CustomPaint(
                      painter: _KnobPainter(
                        angle: angle,
                        color: widget.color,
                        enabled: widget.enabled,
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: Text(
                      widget.readout,
                      style: TacType.mono(
                        size: 9,
                        weight: FontWeight.w700,
                        color: widget.enabled ? TacColors.text : TacColors.dim,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KnobPainter extends CustomPainter {
  const _KnobPainter({
    required this.angle,
    required this.color,
    required this.enabled,
  });

  final double angle;
  final Color color;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 1;
    final dim = enabled ? 1.0 : 0.45;

    // Ombra sotto la manopola.
    canvas.drawCircle(
      center + const Offset(0, 2.5),
      radius * 0.94,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );

    // Ghiera zigrinata.
    final teeth = Paint()
      ..color = const Color(0xFF4B5D50).withValues(alpha: dim)
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 44; i++) {
      final angle = i / 44 * math.pi * 2;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * (radius * 0.80),
        center + direction * (radius * 0.99),
        teeth,
      );
    }

    // Corpo in metallo spazzolato.
    final body = Rect.fromCircle(center: center, radius: radius * 0.83);
    canvas.drawCircle(
      center,
      radius * 0.83,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.38, -0.45),
          radius: 1.0,
          colors: [Color(0xFF7C8F80), Color(0xFF3C4C40), Color(0xFF111913)],
          stops: [0, 0.58, 1],
        ).createShader(body)
        ..color = Colors.white.withValues(alpha: dim),
    );

    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.10 * dim);
    canvas.drawCircle(center, radius * 0.64, ring);
    canvas.drawCircle(center, radius * 0.36, ring);

    // Indice di sintonia.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final pointerColor = enabled ? color : TacColors.dim;
    canvas.drawLine(
      Offset(0, -radius * 0.20),
      Offset(0, -radius * 0.73),
      Paint()
        ..color = pointerColor.withValues(alpha: 0.35)
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawLine(
      Offset(0, -radius * 0.20),
      Offset(0, -radius * 0.73),
      Paint()
        ..color = pointerColor
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();

    // Tappo centrale.
    final cap = Rect.fromCircle(center: center, radius: radius * 0.30);
    canvas.drawCircle(
      center,
      radius * 0.30,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.3, -0.4),
          colors: [Color(0xFF2C3A30), Color(0xFF0B120D)],
        ).createShader(cap),
    );
    canvas.drawCircle(center, radius * 0.30, ring);
  }

  @override
  bool shouldRepaint(covariant _KnobPainter oldDelegate) {
    return oldDelegate.angle != angle ||
        oldDelegate.color != color ||
        oldDelegate.enabled != enabled;
  }
}
