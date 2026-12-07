import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/channel_colors.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/radio_controller.dart';
import 'channel_selector.dart';
import 'radio_knob.dart';

/// Frontale della radio: telaio in metallo spazzolato, griglia dell'altoparlante,
/// display LCD, spie TX/RX/MON, manopola di sintonia e scala analogica.
class RadioFaceplate extends StatefulWidget {
  const RadioFaceplate({super.key, required this.controller});

  final RadioController controller;

  @override
  State<RadioFaceplate> createState() => _RadioFaceplateState();
}

class _RadioFaceplateState extends State<RadioFaceplate> {
  late final Timer _clock;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _step(int delta) {
    final channels = widget.controller.channels;
    if (channels.length < 2) {
      return;
    }
    final current = widget.controller.activeChannelId;
    final index = current == null
        ? 0
        : channels.indexWhere((channel) => channel.id == current);
    final next = ((index < 0 ? 0 : index) + delta) % channels.length;
    widget.controller.selectChannel(channels[next].id);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final channels = controller.channels;
    final active = controller.activeChannel;
    final index = active == null
        ? -1
        : channels.indexWhere((channel) => channel.id == active.id);
    final color = controller.channelColor(active?.id);
    final openChannel = controller.openChannel;
    final monitoring = controller.monitorTalkerCallsign;
    final transmitting = controller.isTransmitting;
    final receiving = controller.isBusy || monitoring != null;

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2B3A31), Color(0xFF101812), Color(0xFF1D2A21)],
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF4C6052), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: const CustomPaint(painter: _BrushedMetalPainter()),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TR-446',
                          style: TacType.display(size: 16, letterSpacing: 2.2),
                        ),
                        Text(
                          'FIELD RADIO',
                          style: TacType.mono(
                            size: 5.5,
                            color: TacColors.dim,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 9),
                    const Expanded(child: _SpeakerGrille(height: 23)),
                    const SizedBox(width: 9),
                    Column(
                      children: [
                        Row(
                          children: [
                            _Lamp(
                              label: 'TX',
                              on: transmitting,
                              color: TacColors.primary,
                            ),
                            const SizedBox(width: 6),
                            _Lamp(
                              label: 'RX',
                              on: receiving,
                              color: TacColors.blue,
                            ),
                            const SizedBox(width: 6),
                            _Lamp(
                              label: 'MON',
                              on: openChannel != null,
                              color: controller.channelColor(openChannel?.id),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          formatClock(_now),
                          style: TacType.mono(
                            size: 7.5,
                            weight: FontWeight.w700,
                            color: TacColors.muted,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF07150D),
                    border: Border.all(color: TacColors.line),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.16),
                        blurRadius: 14,
                        spreadRadius: -3,
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      const Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(painter: _LcdPainter()),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Text(
                                index < 0
                                    ? 'CH --'
                                    : 'CH ${(index + 1).toString().padLeft(2, '0')}',
                                style: TacType.mono(
                                  size: 8,
                                  weight: FontWeight.w700,
                                  color: color,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                transmitting
                                    ? 'TX'
                                    : receiving
                                    ? 'RX'
                                    : controller.isConnected
                                    ? 'STBY'
                                    : 'LINK OFF',
                                style: TacType.mono(
                                  size: 7.5,
                                  weight: FontWeight.w700,
                                  color: transmitting
                                      ? TacColors.primary
                                      : receiving
                                      ? TacColors.blue
                                      : TacColors.muted,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              const SizedBox(width: 7),
                              _SignalBars(
                                connected: controller.isConnected,
                                active: transmitting || receiving,
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0, 0.15),
                                      end: Offset.zero,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                            child: Row(
                              key: ValueKey(active?.id),
                              children: [
                                Container(width: 2, height: 30, color: color),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    active?.name ?? '—',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TacType.display(
                                      size: 31,
                                      letterSpacing: 2.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 1),
                          Row(
                            children: [
                              Text(
                                active?.frequency ?? '---.---',
                                style: TacType.mono(
                                  size: 12,
                                  weight: FontWeight.w700,
                                  color: TacColors.amber,
                                  letterSpacing: 2,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                controller.hasChannelKey(active?.id ?? '')
                                    ? Icons.lock_outline_rounded
                                    : Icons.lock_open_rounded,
                                size: 10,
                                color:
                                    controller.hasChannelKey(active?.id ?? '')
                                    ? TacColors.primary
                                    : TacColors.muted,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                controller.hasChannelKey(active?.id ?? '')
                                    ? 'AES-256'
                                    : 'APERTO',
                                style: TacType.mono(
                                  size: 6.5,
                                  color: TacColors.dim,
                                  letterSpacing: 0.6,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                openChannel == null
                                    ? 'MON OFF'
                                    : 'MON ${openChannel.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TacType.mono(
                                  size: 6.5,
                                  weight: FontWeight.w700,
                                  color: openChannel == null
                                      ? TacColors.dim
                                      : controller.channelColor(openChannel.id),
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                          if (monitoring != null) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 10,
                                  color: controller.channelColor(
                                    openChannel?.id,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'MON RX · $monitoring',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TacType.mono(
                                      size: 7.5,
                                      weight: FontWeight.w700,
                                      color: controller.channelColor(
                                        openChannel?.id,
                                      ),
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 9),
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 7, 8, 6),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF18231B), Color(0xFF0A110C)],
                    ),
                    border: Border.all(color: TacColors.line),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      RadioKnob(
                        label: 'CH',
                        readout: index < 0
                            ? '--'
                            : (index + 1).toString().padLeft(2, '0'),
                        position: channels.length <= 1
                            ? 0.5
                            : index / (channels.length - 1),
                        color: color,
                        enabled: channels.isNotEmpty,
                        onStep: _step,
                        onTap: channels.isEmpty
                            ? null
                            : () => showChannelPicker(context, controller),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'DIAL · SINTONIA',
                                  style: TacType.label(
                                    size: 6,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  active?.frequency ?? '---.---',
                                  style: TacType.mono(
                                    size: 8,
                                    weight: FontWeight.w700,
                                    color: TacColors.amber,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            SizedBox(
                              height: 30,
                              child: CustomPaint(
                                painter: _DialPainter(
                                  count: channels.length,
                                  active: index,
                                  color: color,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                _TactileKey(
                                  icon: Icons.chevron_left_rounded,
                                  enabled: channels.length > 1,
                                  onTap: () => _step(-1),
                                ),
                                const SizedBox(width: 4),
                                _TactileKey(
                                  icon: Icons.chevron_right_rounded,
                                  enabled: channels.length > 1,
                                  onTap: () => _step(1),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    channels.isEmpty ? 'NESSUNA BANDA' : 'TRASCINA LA GHERA O TOCCA PER SCEGLIERE',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TacType.mono(
                                      size: 5.2,
                                      color: TacColors.dim,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Positioned(top: 3, left: 3, child: _Screw()),
          const Positioned(top: 3, right: 3, child: _Screw()),
          const Positioned(bottom: 3, left: 3, child: _Screw()),
          const Positioned(bottom: 3, right: 3, child: _Screw()),
        ],
      ),
    );
  }
}

class _SpeakerGrille extends StatelessWidget {
  const _SpeakerGrille({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0A100B), Color(0xFF050906)],
        ),
        border: Border.all(color: const Color(0xFF34443A)),
        borderRadius: BorderRadius.circular(height / 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: const CustomPaint(painter: _GrillePainter()),
    );
  }
}

class _GrillePainter extends CustomPainter {
  const _GrillePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const spacing = 6.4;
    const radius = 1.35;
    final hole = Paint()..color = const Color(0xFF010402);
    final rim = Paint()
      ..color = Colors.white.withValues(alpha: 0.09)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    final columns = (size.width / spacing).floor();
    final rows = size.height >= 20 ? 3 : 2;
    final offsetX = (size.width - (columns - 1) * spacing) / 2;
    for (var row = 0; row < rows; row++) {
      final y = size.height * (row + 1) / (rows + 1);
      for (var column = 0; column < columns; column++) {
        final center = Offset(offsetX + column * spacing, y);
        canvas.drawCircle(center, radius, hole);
        canvas.drawCircle(center.translate(0, -0.5), radius, rim);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GrillePainter oldDelegate) => false;
}

class _Lamp extends StatelessWidget {
  const _Lamp({required this.label, required this.on, required this.color});

  final String label;
  final bool on;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? color : const Color(0xFF16221A),
            border: Border.all(color: on ? color : TacColors.line, width: 0.8),
            boxShadow: on
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.55),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TacType.mono(
            size: 5.5,
            weight: FontWeight.w700,
            color: on ? color : TacColors.dim,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

class _SignalBars extends StatelessWidget {
  const _SignalBars({required this.connected, required this.active});

  final bool connected;
  final bool active;

  static const _heights = <double>[4, 6.5, 9, 11.5];

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(_heights.length, (index) {
        final lit = connected;
        return Container(
          width: 2.5,
          height: _heights[index],
          margin: const EdgeInsets.only(left: 1.5),
          color: lit
              ? (active ? TacColors.amber : TacColors.primary).withValues(
                  alpha: 0.55 + index * 0.15,
                )
              : TacColors.line,
        );
      }),
    );
  }
}

class _TactileKey extends StatelessWidget {
  const _TactileKey({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 22,
        height: 18,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF2A382E), Color(0xFF0D140F)],
          ),
          border: Border.all(
            color: enabled ? TacColors.lineHot : TacColors.line,
          ),
        ),
        child: Icon(
          icon,
          size: 14,
          color: enabled ? TacColors.primary : TacColors.line,
        ),
      ),
    );
  }
}

class _Screw extends StatelessWidget {
  const _Screw();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFF4A5B4E), Color(0xFF161E18)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: const Color(0xFF232F26), width: 0.6),
      ),
      child: Center(
        child: Container(width: 4, height: 0.8, color: const Color(0xFF060A07)),
      ),
    );
  }
}

class _BrushedMetalPainter extends CustomPainter {
  const _BrushedMetalPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.012)
      ..strokeWidth = 0.6;
    for (var y = 0.0; y < size.height; y += 2.4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    final edge = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.05),
          Colors.transparent,
          Colors.black.withValues(alpha: 0.18),
        ],
        stops: const [0, 0.45, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, edge);
  }

  @override
  bool shouldRepaint(covariant _BrushedMetalPainter oldDelegate) => false;
}

class _DialPainter extends CustomPainter {
  const _DialPainter({
    required this.count,
    required this.active,
    required this.color,
  });

  final int count;
  final int active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rail = Rect.fromLTWH(0, 6, size.width, 16);
    canvas.drawRect(rail, Paint()..color = const Color(0xFF050B07));
    canvas.drawRect(
      rail,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0xFF26342B),
    );

    if (count <= 0) {
      final dash = Paint()
        ..color = TacColors.dim.withValues(alpha: 0.5)
        ..strokeWidth = 0.8;
      for (var x = 8.0; x < size.width - 8; x += 10) {
        canvas.drawLine(Offset(x, 14), Offset(x + 4, 14), dash);
      }
      return;
    }

    const inset = 9.0;
    final span = math.max(0.0, size.width - inset * 2);
    final step = count == 1 ? 0.0 : span / (count - 1);
    double xAt(int index) => count == 1 ? size.width / 2 : inset + step * index;

    final tick = Paint()
      ..color = TacColors.muted.withValues(alpha: 0.45)
      ..strokeWidth = 0.7;
    final major = Paint()
      ..color = TacColors.muted.withValues(alpha: 0.85)
      ..strokeWidth = 1.1;

    for (var i = 0; i < count; i++) {
      final x = xAt(i);
      canvas.drawLine(Offset(x, 7), Offset(x, 17), major);
      final label = TextPainter(
        text: TextSpan(
          text: '${i + 1}',
          style: TacType.mono(
            size: 6,
            weight: FontWeight.w700,
            color: i == active ? color : TacColors.dim,
            letterSpacing: 0.2,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(
        canvas,
        Offset(x - label.width / 2, size.height - label.height - 1),
      );
      if (i < count - 1) {
        final mid = x + step / 2;
        for (var k = 1; k <= 2; k++) {
          final mx = x + step * k / 3;
          canvas.drawLine(Offset(mx, 11), Offset(mx, 17), tick);
        }
        canvas.drawLine(Offset(mid, 7), Offset(mid, 10), tick);
      }
    }

    if (active >= 0 && active < count) {
      final x = xAt(active);
      final glow = Paint()
        ..color = color.withValues(alpha: 0.25)
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawLine(Offset(x, 7), Offset(x, 22), glow);
      final needle = Paint()
        ..color = color
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset(x, 7), Offset(x, 22), needle);
      final marker = Path()
        ..moveTo(x, 0)
        ..lineTo(x - 4, 5)
        ..lineTo(x + 4, 5)
        ..close();
      canvas.drawPath(marker, Paint()..color = color.withValues(alpha: 0.9));
    }
  }

  @override
  bool shouldRepaint(covariant _DialPainter oldDelegate) {
    return oldDelegate.count != count ||
        oldDelegate.active != active ||
        oldDelegate.color != color;
  }
}

class _LcdPainter extends CustomPainter {
  const _LcdPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scan = Paint()
      ..color = Colors.white.withValues(alpha: 0.014)
      ..strokeWidth = 1;
    for (var y = 1.0; y < size.height; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scan);
    }
    final glare = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Colors.white.withValues(alpha: 0.05), Colors.transparent],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.7));
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height * 0.7), glare);
  }

  @override
  bool shouldRepaint(covariant _LcdPainter oldDelegate) => false;
}

/// Etichetta colorata del canale, usata da mappa, lista canali e widget.
class ChannelColorTag extends StatelessWidget {
  const ChannelColorTag({
    super.key,
    required this.color,
    this.label,
    this.compact = false,
  });

  final Color color;
  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, color: color),
        if (label != null) ...[
          const SizedBox(width: 5),
          Text(
            label!,
            style: TacType.mono(
              size: compact ? 7 : 8,
              weight: FontWeight.w700,
              color: color,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ],
    );
  }
}

/// Utilità condivisa per l'etichetta colore di un canale.
String channelColorName(RadioController controller, String channelId) {
  final index = controller.channelIndex(channelId);
  return index < 0 ? 'TEAM' : ChannelPalette.nameAt(index);
}
