import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';
import '../services/relay_service.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_key_sheet.dart';
import '../widgets/connection_badge.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_sheet.dart';
import '../widgets/ptt_button.dart';
import '../widgets/radio_faceplate.dart';
import '../widgets/section_label.dart';
import '../widgets/status_pill.dart';
import '../widgets/tactical_button.dart';
import '../widgets/tactical_card.dart';
import '../widgets/tac_header.dart';
import '../widgets/vu_meter.dart';
import 'settings_screen.dart';
import 'sos_screen.dart';

class RadioScreen extends StatefulWidget {
  const RadioScreen({
    super.key,
    required this.onOpenChat,
    required this.onOpenChannels,
    this.onOpenMap,
  });

  final VoidCallback onOpenChat;
  final VoidCallback onOpenChannels;
  final VoidCallback? onOpenMap;

  @override
  State<RadioScreen> createState() => _RadioScreenState();
}

class _RadioScreenState extends State<RadioScreen> {
  bool _priority = false;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final active = controller.activeChannel;
    final hasKey = active != null && controller.hasChannelKey(active.id);
    final lastMessage = controller.activeMessages.isEmpty
        ? null
        : controller.activeMessages.last;

    return Column(
      children: [
        TacHeader(
          title: 'Tactical Radio',
          subtitle:
              '${controller.callsign} · ${controller.isCommander ? 'COMANDANTE' : 'OPERATORE'}',
          actions: [
            ConnectionBadge(
              state: controller.relayState,
              authenticated: controller.authenticated,
            ),
            IconButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              ),
              icon: const Icon(Icons.settings_outlined, size: 19),
              color: TacColors.muted,
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 96),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!controller.isConnected)
                  _ConnectionCard(
                    state: controller.relayState,
                    onRetry: controller.retryConnection,
                  ),
                const SizedBox(height: 4),
                if (controller.channels.isEmpty)
                  TacticalCard(
                    borderColor: TacColors.amber.withValues(alpha: 0.35),
                    accent: TacColors.amber,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NESSUNA RETE CONFIGURATA',
                          style: TacType.mono(
                            size: 10,
                            weight: FontWeight.w700,
                            color: TacColors.amber,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Crea il primo canale per iniziare a trasmettere.',
                          style: TacType.body(size: 12, color: TacColors.muted),
                        ),
                        const SizedBox(height: 10),
                        TacticalButton(
                          label: 'Apri canali',
                          icon: Icons.graphic_eq_rounded,
                          compact: true,
                          onPressed: widget.onOpenChannels,
                        ),
                      ],
                    ),
                  )
                else
                  RadioFaceplate(controller: controller),
                const SizedBox(height: 10),
                if (controller.openChannel != null &&
                    controller.openChannelId != active?.id)
                  _OpenChannelStrip(controller: controller),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SectionLabel(
                        'Operatori · ${controller.activeMembers.length}',
                      ),
                    ),
                    if (controller.isCommander)
                      GestureDetector(
                        onTap: () => setState(() => _priority = !_priority),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _priority
                                ? TacColors.amber.withValues(alpha: 0.12)
                                : Colors.transparent,
                            border: Border.all(
                              color: _priority
                                  ? TacColors.amber
                                  : TacColors.line,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.bolt_rounded,
                                size: 12,
                                color: _priority
                                    ? TacColors.amber
                                    : TacColors.dim,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'PRIORITÀ',
                                style: TacType.mono(
                                  size: 7.5,
                                  weight: FontWeight.w700,
                                  color: _priority
                                      ? TacColors.amber
                                      : TacColors.dim,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                if (controller.activeMembers.isEmpty)
                  Text(
                    'Nessun operatore in ascolto su questo canale.',
                    style: TacType.body(size: 11.5, color: TacColors.dim),
                  )
                else
                  SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: controller.activeMembers.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (context, index) {
                        final member = controller.activeMembers[index];
                        return MemberAvatar(
                          member: member,
                          size: 38,
                          showCallsign: true,
                          onTap: () => showMemberSheet(
                            context,
                            controller,
                            member,
                            onMessage: widget.onOpenChat,
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
                VuMeter(
                  level: controller.level,
                  transmitting: controller.isTransmitting,
                  receiving: controller.isBusy && !controller.isTransmitting,
                ),
                const SizedBox(height: 2),
                Center(
                  child: PttButton(
                    enabled: controller.isConnected && active != null,
                    transmitting: controller.isTransmitting,
                    pressed: controller.pttPressed,
                    busy: controller.isBusy,
                    talker: controller.talkerCallsign,
                    priority: _priority && controller.isCommander,
                    latched: controller.pttToggleMode,
                    onPressStart: () => controller.beginPtt(
                      priority: _priority && controller.isCommander,
                    ),
                    onPressEnd: controller.endPtt,
                  ),
                ),
                const SizedBox(height: 14),
                _MyStatusRow(
                  status: controller.myStatus,
                  onTap: () => _pickStatus(context, controller),
                ),
                const SizedBox(height: 10),
                _OpenChannelLatch(
                  controller: controller,
                  onTap: active == null
                      ? null
                      : () => controller.toggleOpenChannel(active.id),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TacticalButton(
                        label: 'SOS',
                        icon: Icons.sos_rounded,
                        variant: TacticalButtonVariant.danger,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SosScreen(onOpenMap: widget.onOpenMap),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TacticalButton(
                        label: 'Posizione',
                        icon: Icons.my_location_rounded,
                        onPressed: controller.sendLocationNow,
                      ),
                    ),
                    if (hasKey) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: TacticalButton(
                          label: 'Chiave',
                          icon: Icons.key_rounded,
                          onPressed: () =>
                              showChannelKeySheet(context, controller),
                        ),
                      ),
                    ],
                  ],
                ),
                if (lastMessage != null) ...[
                  const SizedBox(height: 16),
                  SectionLabel(
                    'Ultimo traffico',
                    trailing: controller.unreadFor(active?.id ?? '') > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            color: TacColors.amber,
                            child: Text(
                              '${controller.unreadFor(active?.id ?? '')} NEW',
                              style: TacType.mono(
                                size: 7,
                                weight: FontWeight.w700,
                                color: TacColors.black,
                              ),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 8),
                  TacticalCard(
                    onTap: widget.onOpenChat,
                    padding: const EdgeInsets.all(12),
                    accent: TacColors.lineHot,
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          color: TacColors.primary.withValues(alpha: 0.07),
                          child: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 17,
                            color: TacColors.primary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    lastMessage.fromCallsign,
                                    style: TacType.mono(
                                      size: 9,
                                      weight: FontWeight.w700,
                                      color: TacColors.text,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    formatClock(lastMessage.sentAt),
                                    style: TacType.mono(
                                      size: 8,
                                      color: TacColors.dim,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                lastMessage.decryptFailed
                                    ? 'Messaggio cifrato · chiave mancante'
                                    : lastMessage.text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TacType.body(
                                  size: 12,
                                  color: lastMessage.decryptFailed
                                      ? TacColors.amber
                                      : TacColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: TacColors.dim,
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Center(
                  child: Text(
                    'AES-256-GCM · PCM16 16 kHz · FRAME 40 MS',
                    style: TacType.mono(
                      size: 7.5,
                      color: TacColors.dim,
                      letterSpacing: 1.2,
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

  Future<void> _pickStatus(
    BuildContext context,
    RadioController controller,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: TacColors.surface,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'IL MIO STATO',
                style: TacType.display(size: 24, letterSpacing: 2),
              ),
              const SizedBox(height: 4),
              Text(
                'Aggiorna la tua disponibilità per tutta la squadra.',
                style: TacType.body(size: 12, color: TacColors.muted),
              ),
              const SizedBox(height: 14),
              ...TacticalStatus.values.map(
                (status) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: TacticalCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    accent: status.color,
                    onTap: () {
                      controller.setStatus(status);
                      Navigator.of(context).pop();
                    },
                    child: Row(
                      children: [
                        StatusPill(status: status),
                        const SizedBox(width: 10),
                        Text(
                          status.label,
                          style: TacType.mono(
                            size: 9.5,
                            color: TacColors.muted,
                          ),
                        ),
                        const Spacer(),
                        if (controller.myStatus == status)
                          const Icon(
                            Icons.check_rounded,
                            size: 17,
                            color: TacColors.primary,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpenChannelLatch extends StatelessWidget {
  const _OpenChannelLatch({required this.controller, required this.onTap});

  final RadioController controller;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final active = controller.activeChannel;
    final open = active != null && controller.isChannelOpen(active.id);
    final color = controller.channelColor(active?.id);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: open
              ? color.withValues(alpha: 0.09)
              : TacColors.surface.withValues(alpha: 0.6),
          border: Border.all(
            color: open ? color.withValues(alpha: 0.7) : TacColors.line,
          ),
        ),
        child: Row(
          children: [
            Icon(
              open
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 17,
              color: open ? color : TacColors.dim,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CANALE APERTO',
                    style: TacType.mono(
                      size: 8.5,
                      weight: FontWeight.w700,
                      color: open ? color : TacColors.muted,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    open
                        ? 'In ascolto continuo e PTT a scatto: tocca il pulsante per parlare senza tenere premuto.'
                        : 'Mantieni ${active?.name ?? 'il canale'} in ascolto e attiva il PTT a scatto.',
                    style: TacType.body(
                      size: 10.5,
                      color: TacColors.dim,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: open
                    ? color.withValues(alpha: 0.16)
                    : Colors.transparent,
                border: Border.all(color: open ? color : TacColors.line),
              ),
              child: Text(
                open ? 'APERTO' : 'CHIUSO',
                style: TacType.mono(
                  size: 7,
                  weight: FontWeight.w700,
                  color: open ? color : TacColors.dim,
                  letterSpacing: 0.7,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpenChannelStrip extends StatelessWidget {
  const _OpenChannelStrip({required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    final channel = controller.openChannel;
    if (channel == null) {
      return const SizedBox.shrink();
    }
    final color = controller.channelColor(channel.id);
    final monitor = controller.monitorTalkerCallsign;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            Container(width: 3, height: 20, color: color),
            const SizedBox(width: 8),
            Icon(Icons.graphic_eq_rounded, size: 13, color: color),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                monitor == null
                    ? 'MON · ${channel.name} in ascolto'
                    : 'MON · $monitor sta parlando su ${channel.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TacType.mono(
                  size: 8,
                  weight: FontWeight.w700,
                  color: color,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            GestureDetector(
              onTap: () => controller.toggleOpenChannel(channel.id),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: color.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MyStatusRow extends StatelessWidget {
  const _MyStatusRow({required this.status, required this.onTap});

  final TacticalStatus status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('IL MIO STATO', style: TacType.label(size: 7.5)),
          const SizedBox(width: 7),
          StatusPill(status: status),
          const SizedBox(width: 4),
          const Icon(Icons.expand_more_rounded, size: 14, color: TacColors.dim),
        ],
      ),
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.state, required this.onRetry});

  final RelayConnectionState state;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final connecting =
        state == RelayConnectionState.connecting ||
        state == RelayConnectionState.reconnecting;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TacticalCard(
        borderColor: connecting
            ? TacColors.amber.withValues(alpha: 0.4)
            : TacColors.red.withValues(alpha: 0.4),
        accent: connecting ? TacColors.amber : TacColors.red,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(
              connecting ? Icons.sync_rounded : Icons.wifi_off_rounded,
              size: 18,
              color: connecting ? TacColors.amber : TacColors.red,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    connecting
                        ? 'RICONNESSIONE AL RELAY'
                        : 'RELAY NON RAGGIUNGIBILE',
                    style: TacType.mono(
                      size: 9,
                      weight: FontWeight.w700,
                      color: connecting ? TacColors.amber : TacColors.red,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    connecting
                        ? 'La sessione verrà ripristinata automaticamente.'
                        : 'Controlla Tailscale, WiFi e l\'indirizzo del relay.',
                    style: TacType.body(size: 11, color: TacColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TacticalButton(
              label: 'Retry',
              compact: true,
              onPressed: connecting ? null : onRetry,
            ),
          ],
        ),
      ),
    );
  }
}
