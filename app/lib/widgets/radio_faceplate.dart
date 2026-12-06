import 'dart:async';

import 'package:flutter/material.dart';

import '../core/channel_colors.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../state/radio_controller.dart';
import 'channel_selector.dart';

/// Frontale della radio: telaio, display LCD, spie TX/RX/MON, selettore canali
/// a scatti e barre di segnale. Sostituisce il selettore "da app" con un
/// pannello che ricorda un apparato portatile da campo.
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
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 13),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1A241C), Color(0xFF0A100C), Color(0xFF111A13)],
        ),
        border: Border.all(color: TacColors.lineHot),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TR-446',
                        style: TacType.display(size: 17, letterSpacing: 2.6),
                      ),
                      Text(
                        'TACTICAL FIELD RADIO',
                        style: TacType.mono(
                          size: 6.5,
                          color: TacColors.dim,
                          letterSpacing: 1.6,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  _Lamp(
                    label: 'TX',
                    on: transmitting,
                    color: TacColors.primary,
                  ),
                  const SizedBox(width: 7),
                  _Lamp(label: 'RX', on: receiving, color: TacColors.blue),
                  const SizedBox(width: 7),
                  _Lamp(
                    label: 'MON',
                    on: openChannel != null,
                    color: controller.channelColor(openChannel?.id),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatClock(_now),
                    style: TacType.mono(
                      size: 8,
                      weight: FontWeight.w700,
                      color: TacColors.muted,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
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
                              color: controller.hasChannelKey(active?.id ?? '')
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
                                color: controller.channelColor(openChannel?.id),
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
              const SizedBox(height: 8),
              Row(
                children: [
                  _SelectorButton(
                    icon: Icons.chevron_left_rounded,
                    color: color,
                    enabled: channels.length > 1,
                    onTap: () => _step(-1),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: channels.isEmpty
                          ? null
                          : () => showChannelPicker(context, controller),
                      behavior: HitTestBehavior.opaque,
                      child: Column(
                        children: [
                          Text(
                            channels.isEmpty
                                ? 'NESSUN CANALE'
                                : 'SELETTORE · ${(index + 1).toString().padLeft(2, '0')}/${channels.length.toString().padLeft(2, '0')}',
                            style: TacType.label(size: 6.8, letterSpacing: 1.3),
                          ),
                          const SizedBox(height: 5),
                          SizedBox(
                            height: 6,
                            child: Row(
                              children: List.generate(channels.length, (i) {
                                final channel = channels[i];
                                final selected = channel.id == active?.id;
                                return Expanded(
                                  child: GestureDetector(
                                    onTap: () =>
                                        controller.selectChannel(channel.id),
                                    child: Container(
                                      height: selected ? 6 : 3,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 1.5,
                                      ),
                                      color: controller
                                          .channelColor(channel.id)
                                          .withValues(
                                            alpha: selected ? 1 : 0.4,
                                          ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _SelectorButton(
                    icon: Icons.chevron_right_rounded,
                    color: color,
                    enabled: channels.length > 1,
                    onTap: () => _step(1),
                  ),
                ],
              ),
            ],
          ),
          const Positioned(top: 0, left: 0, child: _Screw()),
          const Positioned(top: 0, right: 0, child: _Screw()),
          const Positioned(bottom: 0, left: 0, child: _Screw()),
          const Positioned(bottom: 0, right: 0, child: _Screw()),
        ],
      ),
    );
  }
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

class _SelectorButton extends StatelessWidget {
  const _SelectorButton({
    required this.icon,
    required this.color,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 36,
        height: 34,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF1B261E), Color(0xFF0C130E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          border: Border.all(color: TacColors.lineHot),
        ),
        child: Icon(icon, size: 20, color: enabled ? color : TacColors.line),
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
