import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

class PttButton extends StatefulWidget {
  const PttButton({
    super.key,
    required this.enabled,
    required this.transmitting,
    required this.pressed,
    required this.busy,
    required this.onPressStart,
    required this.onPressEnd,
    this.talker,
    this.priority = false,
  });

  final bool enabled;
  final bool transmitting;
  final bool pressed;
  final bool busy;
  final VoidCallback onPressStart;
  final VoidCallback onPressEnd;
  final String? talker;
  final bool priority;

  @override
  State<PttButton> createState() => _PttButtonState();
}

class _PttButtonState extends State<PttButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    if (widget.transmitting) {
      _pulse.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PttButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.transmitting && !_pulse.isAnimating) {
      _pulse.repeat();
    } else if (!widget.transmitting && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.reset();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.transmitting;
    final accent = active
        ? TacColors.primary
        : widget.busy
        ? TacColors.amber
        : TacColors.primaryDim;
    final status = active
        ? 'TRASMISSIONE IN CORSO'
        : widget.pressed
        ? 'APERTURA CANALE…'
        : widget.busy
        ? 'RICEZIONE${widget.talker != null ? ' · ${widget.talker}' : ''} · PUOI PARLARE'
        : 'TIENI PREMUTO PER PARLARE';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 252,
          height: 238,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (active)
                    for (var i = 0; i < 3; i++)
                      Transform.scale(
                        scale: 1 + ((_pulse.value + i / 3) % 1) * 0.22,
                        child: Container(
                          width: 190,
                          height: 190,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: TacColors.primary.withValues(
                                alpha:
                                    0.24 * (1 - ((_pulse.value + i / 3) % 1)),
                              ),
                              width: 1.4,
                            ),
                          ),
                        ),
                      ),
                  CustomPaint(
                    size: const Size(252, 238),
                    painter: _RingPainter(accent: accent, active: active),
                  ),
                  Listener(
                    onPointerDown: widget.enabled
                        ? (_) {
                            HapticFeedback.mediumImpact();
                            widget.onPressStart();
                          }
                        : null,
                    onPointerUp: (_) => widget.onPressEnd(),
                    onPointerCancel: (_) => widget.onPressEnd(),
                    child: Semantics(
                      button: true,
                      label: 'Push to talk',
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 178,
                        height: 178,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: active
                                ? [
                                    TacColors.primary.withValues(alpha: 0.95),
                                    const Color(0xFF2E9B58),
                                  ]
                                : [TacColors.surface2, const Color(0xFF0A120D)],
                          ),
                          border: Border.all(
                            color: active
                                ? TacColors.primary
                                : widget.busy
                                ? TacColors.amber.withValues(alpha: 0.6)
                                : TacColors.lineHot,
                            width: 1.6,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(
                                alpha: active ? 0.34 : 0.12,
                              ),
                              blurRadius: active ? 40 : 18,
                              spreadRadius: active ? 8 : 2,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              active
                                  ? Icons.wifi_tethering_rounded
                                  : Icons.mic_none_rounded,
                              size: 48,
                              color: active ? TacColors.black : accent,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              active ? 'ON AIR' : 'PTT',
                              style: TacType.display(
                                size: 30,
                                color: active
                                    ? TacColors.black
                                    : TacColors.text,
                                letterSpacing: 3,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.priority
                                  ? 'PRIORITÀ COMANDANTE'
                                  : 'PUSH TO TALK',
                              style: TacType.mono(
                                size: 7.5,
                                weight: FontWeight.w700,
                                color: active
                                    ? TacColors.black.withValues(alpha: 0.7)
                                    : TacColors.muted,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Text(
          status,
          textAlign: TextAlign.center,
          style: TacType.mono(
            size: 9.5,
            weight: FontWeight.w700,
            color: active
                ? TacColors.primary
                : widget.busy
                ? TacColors.amber
                : TacColors.muted,
            letterSpacing: 1.4,
          ),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.accent, required this.active});

  final Color accent;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.42;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = accent.withValues(alpha: active ? 0.55 : 0.28);
    const segments = 48;
    for (var i = 0; i < segments; i++) {
      if (i % 3 == 0) {
        continue;
      }
      final start = (i / segments) * math.pi * 2;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        (math.pi * 2 / segments) * 0.7,
        false,
        paint,
      );
    }
    final tickPaint = Paint()
      ..strokeWidth = 1
      ..color = TacColors.muted.withValues(alpha: 0.4);
    for (var i = 0; i < 8; i++) {
      final angle = (i / 8) * math.pi * 2 - math.pi / 2;
      final inner = Offset(
        center.dx + math.cos(angle) * (radius + 6),
        center.dy + math.sin(angle) * (radius + 6),
      );
      final outer = Offset(
        center.dx + math.cos(angle) * (radius + (i % 2 == 0 ? 14 : 9)),
        center.dy + math.sin(angle) * (radius + (i % 2 == 0 ? 14 : 9)),
      );
      canvas.drawLine(inner, outer, tickPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.active != active || oldDelegate.accent != accent;
  }
}
