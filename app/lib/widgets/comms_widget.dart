import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../screens/sos_screen.dart';
import '../state/radio_controller.dart';

/// Widget di comunicazione rapida: resta sopra ogni schermata (tranne radio e
/// chat) e si espande in un mini-pannello con PTT, SOS, posizione, chat e
/// canale aperto. Sostituisce il vecchio pulsante SOS flottante.
class CommsWidget extends StatefulWidget {
  const CommsWidget({super.key, required this.onOpenChat, this.onOpenMap});

  final VoidCallback onOpenChat;
  final VoidCallback? onOpenMap;

  @override
  State<CommsWidget> createState() => _CommsWidgetState();
}

class _CommsWidgetState extends State<CommsWidget> {
  bool _expanded = false;

  void _toggle() {
    HapticFeedback.selectionClick();
    setState(() => _expanded = !_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final active = controller.activeChannel;
    final color = controller.channelColor(active?.id);
    final transmitting = controller.isTransmitting;
    final receiving =
        controller.isBusy || controller.monitorTalkerCallsign != null;
    final sos = controller.activeSos;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 190),
          curve: Curves.easeOut,
          alignment: Alignment.bottomRight,
          child: _expanded
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _CommsPanel(
                    controller: controller,
                    color: color,
                    onClose: _toggle,
                    onOpenChat: widget.onOpenChat,
                    onOpenMap: widget.onOpenMap,
                  ),
                )
              : const SizedBox(width: 0, height: 0),
        ),
        GestureDetector(
          onTap: _toggle,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF18231B), Color(0xFF070D09)],
              ),
              border: Border.all(
                color: transmitting
                    ? TacColors.primary
                    : receiving
                    ? TacColors.blue
                    : color,
                width: 1.3,
              ),
              boxShadow: [
                BoxShadow(
                  color: (transmitting ? TacColors.primary : color).withValues(
                    alpha: transmitting ? 0.4 : 0.16,
                  ),
                  blurRadius: 16,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: Container(height: 3, color: color),
                ),
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        transmitting
                            ? Icons.wifi_tethering_rounded
                            : receiving
                            ? Icons.volume_up_rounded
                            : Icons.mic_none_rounded,
                        size: 21,
                        color: transmitting
                            ? TacColors.primary
                            : receiving
                            ? TacColors.blue
                            : TacColors.text,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        transmitting
                            ? 'TX'
                            : receiving
                            ? 'RX'
                            : 'COM',
                        style: TacType.mono(
                          size: 6.5,
                          weight: FontWeight.w700,
                          color: transmitting
                              ? TacColors.primary
                              : receiving
                              ? TacColors.blue
                              : TacColors.muted,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (sos != null)
                  Positioned(
                    right: 3,
                    top: 5,
                    child: Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: TacColors.red,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CommsPanel extends StatelessWidget {
  const _CommsPanel({
    required this.controller,
    required this.color,
    required this.onClose,
    required this.onOpenChat,
    this.onOpenMap,
  });

  final RadioController controller;
  final Color color;
  final VoidCallback onClose;
  final VoidCallback onOpenChat;
  final VoidCallback? onOpenMap;

  @override
  Widget build(BuildContext context) {
    final active = controller.activeChannel;
    final open = active != null && controller.isChannelOpen(active.id);
    final connected = controller.isConnected;
    final unread = controller.unread.values.fold<int>(
      0,
      (sum, value) => sum + value,
    );
    final canTalk = connected && active != null;

    return Container(
      width: 262,
      padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
      decoration: BoxDecoration(
        color: TacColors.surface.withValues(alpha: 0.98),
        border: Border.all(color: color.withValues(alpha: 0.55)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(width: 3, height: 16, color: color),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'COMUNICAZIONI',
                  style: TacType.mono(
                    size: 8,
                    weight: FontWeight.w700,
                    color: TacColors.text,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onClose,
                child: const Icon(
                  Icons.close_rounded,
                  size: 15,
                  color: TacColors.dim,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(width: 7, height: 7, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  active == null ? 'NESSUN CANALE' : active.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.display(size: 17, letterSpacing: 1),
                ),
              ),
              Text(
                active?.frequency ?? '---.---',
                style: TacType.mono(size: 8, color: TacColors.amber),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: connected ? TacColors.primary : TacColors.red,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                connected ? 'LINK UP' : 'LINK DOWN',
                style: TacType.mono(
                  size: 6.5,
                  weight: FontWeight.w700,
                  color: connected ? TacColors.primary : TacColors.red,
                  letterSpacing: 0.6,
                ),
              ),
              const Spacer(),
              if (open)
                Text(
                  'MON ${controller.openChannel?.name ?? ''}',
                  style: TacType.mono(
                    size: 6.5,
                    weight: FontWeight.w700,
                    color: controller.channelColor(controller.openChannelId),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _MiniPtt(
            controller: controller,
            color: color,
            canTalk: canTalk,
            latched: open,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _MiniAction(
                icon: Icons.sos_rounded,
                label: 'SOS',
                color: TacColors.red,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SosScreen(onOpenMap: onOpenMap),
                  ),
                ),
              ),
              _MiniAction(
                icon: Icons.my_location_rounded,
                label: 'POS',
                color: TacColors.amber,
                onTap: canTalk ? controller.sendLocationNow : null,
              ),
              _MiniAction(
                icon: Icons.chat_bubble_outline_rounded,
                label: unread > 0 ? 'CHAT $unread' : 'CHAT',
                color: TacColors.text,
                onTap: onOpenChat,
              ),
              _MiniAction(
                icon: open
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                label: 'MON',
                color: open
                    ? controller.channelColor(controller.openChannelId)
                    : TacColors.muted,
                onTap: active == null
                    ? null
                    : () => controller.toggleOpenChannel(active.id),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// PTT compatto del pannello comunicazioni: pressione continua oppure tocco
/// singolo quando il canale aperto abilita la modalità mani libere.
class _MiniPtt extends StatelessWidget {
  const _MiniPtt({
    required this.controller,
    required this.color,
    required this.canTalk,
    required this.latched,
  });

  final RadioController controller;
  final Color color;
  final bool canTalk;
  final bool latched;

  @override
  Widget build(BuildContext context) {
    final transmitting = controller.isTransmitting;
    final surface = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 62,
      decoration: BoxDecoration(
        color: transmitting
            ? TacColors.primary
            : canTalk
            ? color.withValues(alpha: 0.10)
            : TacColors.surface2,
        border: Border.all(
          color: transmitting
              ? TacColors.primary
              : canTalk
              ? color.withValues(alpha: 0.7)
              : TacColors.line,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            transmitting
                ? Icons.wifi_tethering_rounded
                : Icons.mic_none_rounded,
            size: 20,
            color: transmitting
                ? TacColors.black
                : canTalk
                ? color
                : TacColors.dim,
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                transmitting
                    ? 'ON AIR'
                    : controller.isBusy
                    ? 'OCCUPATO'
                    : 'PTT',
                style: TacType.display(
                  size: 17,
                  letterSpacing: 1.6,
                  color: transmitting ? TacColors.black : TacColors.text,
                ),
              ),
              Text(
                transmitting
                    ? (latched ? 'TOCCA PER CHIUDERE' : 'RILASCIA PER CHIUDERE')
                    : canTalk
                    ? (latched
                          ? 'TOCCA PER PARLARE'
                          : 'TIENI PREMUTO PER PARLARE')
                    : 'COLLEGA IL RELAY',
                style: TacType.mono(
                  size: 6,
                  weight: FontWeight.w700,
                  color: transmitting
                      ? TacColors.black.withValues(alpha: 0.7)
                      : canTalk
                      ? TacColors.muted
                      : TacColors.dim,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (latched) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: canTalk ? controller.togglePtt : null,
        child: surface,
      );
    }
    return Listener(
      onPointerDown: canTalk ? (_) => controller.beginPtt() : null,
      onPointerUp: (_) => controller.endPtt(),
      onPointerCancel: (_) => controller.endPtt(),
      child: surface,
    );
  }
}

class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Column(
            children: [
              Container(
                height: 34,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.06),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TacType.mono(
                  size: 5.5,
                  weight: FontWeight.w700,
                  color: color,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
