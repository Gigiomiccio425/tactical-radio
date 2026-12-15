import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';
import '../services/relay_service.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_key_sheet.dart';
import '../widgets/channel_selector.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_sheet.dart';
import '../widgets/ptt_button.dart';
import '../widgets/status_pill.dart';
import '../widgets/vu_meter.dart';
import 'sos_screen.dart';

/// Schermata Radio in Material 3: intestazione operatore, ghiera circolare
/// (CircularProgressIndicator + FilledButton tonale), Slider di sintonia,
/// spettro, controlli e plinto PTT. Le funzioni restano quelle del controller.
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
    final scheme = Theme.of(context).colorScheme;
    final active = controller.activeChannel;
    final hasKey = active != null && controller.hasChannelKey(active.id);
    final lastMessage = controller.activeMessages.isEmpty
        ? null
        : controller.activeMessages.last;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _OperatorHeader(controller: controller, hasKey: hasKey),
        if (!controller.isConnected) ...[
          const SizedBox(height: 12),
          _ConnectionCard(
            state: controller.relayState,
            onRetry: controller.retryConnection,
          ),
        ],
        const SizedBox(height: 4),
        if (controller.channels.isEmpty)
          _EmptyChannelsCard(onOpenChannels: widget.onOpenChannels)
        else
          _Console(controller: controller, priority: _priority),
        if (controller.openChannel != null &&
            controller.openChannelId != active?.id) ...[
          const SizedBox(height: 10),
          _OpenChannelStrip(controller: controller),
        ],
        const SizedBox(height: 20),
        _OperatorsHeader(
          controller: controller,
          priority: _priority,
          onPriority: () => setState(() => _priority = !_priority),
        ),
        const SizedBox(height: 8),
        if (controller.activeMembers.isEmpty)
          Text(
            'Nessun operatore in ascolto su questo canale.',
            style: Theme.of(context).textTheme.bodySmall,
          )
        else
          SizedBox(
            height: 80,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: controller.activeMembers.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final member = controller.activeMembers[index];
                return MemberAvatar(
                  member: member,
                  size: 40,
                  showCallsign: true,
                  onTap: () => showMemberSheet(
                    context,
                    controller,
                    member,
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _pickStatus(context, controller),
            icon: const Icon(Icons.badge_outlined, size: 18),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                StatusPill(status: controller.myStatus),
                const SizedBox(width: 8),
                Text(
                  controller.myStatus.label,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const Icon(Icons.expand_more_rounded, size: 16),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SosScreen(onOpenMap: widget.onOpenMap),
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.errorContainer,
                  foregroundColor: scheme.onErrorContainer,
                ),
                icon: const Icon(Icons.sos_rounded, size: 20),
                label: const Text('SOS'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: controller.sendLocationNow,
                icon: const Icon(Icons.my_location_rounded, size: 20),
                label: const Text('Posizione'),
              ),
            ),
          ],
        ),
        if (hasKey) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => showChannelKeySheet(context, controller),
            icon: const Icon(Icons.key_rounded, size: 18),
            label: const Text('Gestisci chiave canale'),
          ),
        ],
        if (lastMessage != null) ...[
          const SizedBox(height: 16),
          Text(
            'Ultimo traffico',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              onTap: widget.onOpenChat,
              leading: CircleAvatar(
                backgroundColor: scheme.primaryContainer,
                child: Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 18,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              title: Row(
                children: [
                  Text(
                    lastMessage.fromCallsign,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatClock(lastMessage.sentAt),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
              subtitle: Text(
                lastMessage.decryptFailed
                    ? 'Messaggio cifrato · chiave mancante'
                    : lastMessage.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Center(
          child: Text(
            'AES-256-GCM · PCM16 16 kHz · FRAME 40 MS',
            style: TacType.label(size: 8, letterSpacing: 0.8),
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
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Il mio stato',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Aggiorna la tua disponibilità per tutta la squadra.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            ...TacticalStatus.values.map(
              (status) => ListTile(
                leading: StatusPill(status: status),
                title: Text(status.label),
                trailing: controller.myStatus == status
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  controller.setStatus(status);
                  Navigator.of(context).pop();
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _OperatorHeader extends StatelessWidget {
  const _OperatorHeader({required this.controller, required this.hasKey});

  final RadioController controller;
  final bool hasKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = controller.activeChannel;
    final connected = controller.isConnected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'SQUADRA ${controller.callsign} · ${controller.myRoleLabel}',
                style: TacType.label(size: 10, letterSpacing: 0.8),
              ),
            ),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: connected ? scheme.primary : scheme.error,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              connected ? 'IN RETE' : 'OFFLINE',
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: 10,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.4,
                color: connected ? scheme.primary : scheme.error,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          controller.callsign,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              active?.frequency ?? '---.---',
              style: TacType.mono(size: 14, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(width: 8),
            Icon(
              hasKey
                  ? Icons.enhanced_encryption_rounded
                  : Icons.lock_open_rounded,
              size: 13,
              color: hasKey ? scheme.primary : scheme.outline,
            ),
            const SizedBox(width: 3),
            Text(
              hasKey ? 'AES-256' : 'APERTO',
              style: TacType.label(size: 9, color: scheme.onSurfaceVariant),
            ),
            const Spacer(),
            IconButton(
              tooltip: controller.scanning ? 'Ferma scansione' : 'Scansiona',
              onPressed: controller.toggleScan,
              icon: Icon(
                Icons.sensors_rounded,
                color: controller.scanning ? scheme.primary : null,
              ),
            ),
            IconButton(
              tooltip: controller.channelLocked
                  ? 'Sblocca ghiera'
                  : 'Blocca ghiera',
              onPressed: () =>
                  controller.setChannelLock(!controller.channelLocked),
              icon: Icon(
                controller.channelLocked
                    ? Icons.lock_rounded
                    : Icons.lock_open_rounded,
                color: controller.channelLocked ? scheme.secondary : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Console extends StatelessWidget {
  const _Console({required this.controller, required this.priority});

  final RadioController controller;
  final bool priority;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final channels = controller.channels;
    final active = controller.activeChannel;
    final open = active != null && controller.isChannelOpen(active.id);
    final index = active == null
        ? -1
        : channels.indexWhere((channel) => channel.id == active.id);
    final progress = channels.isEmpty || index < 0
        ? 0.0
        : (index + 1) / channels.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 248,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 240,
                height: 240,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 8,
                  strokeCap: StrokeCap.round,
                  backgroundColor: scheme.outlineVariant,
                  color: scheme.primary,
                ),
              ),
              Builder(
                builder: (context) {
                  final latched =
                      controller.pttToggleMode || !controller.pttHold;
                  final transmitting = controller.isTransmitting;
                  final pressed = controller.pttPressed;
                  final busy = controller.isBusy;
                  final enabled = controller.isConnected && active != null;
                  Widget button = SizedBox(
                    width: 132,
                    height: 132,
                    child: FilledButton(
                      onPressed: enabled
                          ? (latched
                              ? () {
                                  HapticFeedback.mediumImpact();
                                  if (transmitting || pressed) {
                                    controller.endPtt();
                                  } else {
                                    controller.beginPtt(
                                      priority: priority && controller.canDispatch,
                                    );
                                  }
                                }
                              : null)
                          : null,
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                        backgroundColor: transmitting
                            ? scheme.secondary
                            : scheme.secondaryContainer,
                        foregroundColor: transmitting
                            ? scheme.onSecondary
                            : scheme.onSecondaryContainer,
                        disabledBackgroundColor: scheme.surfaceContainerHighest,
                        disabledForegroundColor: scheme.outline,
                        elevation: transmitting ? 6 : 2,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            index < 0 ? '--' : (index + 1).toString().padLeft(2, '0'),
                            style: TextStyle(
                              fontFamily: 'Roboto',
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                              color: transmitting
                                  ? scheme.onSecondary
                                  : scheme.onSecondaryContainer,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Icon(
                            transmitting
                                ? Icons.wifi_tethering_rounded
                                : Icons.mic_rounded,
                            size: 28,
                            color: transmitting
                                ? scheme.onSecondary
                                : scheme.onSecondaryContainer,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            transmitting ? 'ON AIR' : 'PTT',
                            style: TextStyle(
                              fontFamily: 'Roboto',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: transmitting
                                  ? scheme.onSecondary
                                  : scheme.onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                  if (!latched) {
                    button = Listener(
                      onPointerDown: enabled
                          ? (_) {
                              HapticFeedback.mediumImpact();
                              controller.beginPtt(
                                priority: priority && controller.canDispatch,
                              );
                            }
                          : null,
                      onPointerUp: enabled ? (_) => controller.endPtt() : null,
                      onPointerCancel: enabled ? (_) => controller.endPtt() : null,
                      child: button,
                    );
                  }
                  return button;
                },
              ),
            ],
          ),
        ),
        Center(
          child: TextButton(
            onPressed: channels.isEmpty
                ? null
                : () => showChannelPicker(context, controller),
            child: Text(
              index < 0
                  ? 'Nessun canale attivo · tocca per scegliere'
                  : 'Canale ${index + 1} di ${channels.length} · ${active?.name ?? ''} · cambia',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (channels.length > 1)
          Slider(
            value: (index < 0 ? 0 : index)
                .toDouble()
                .clamp(0, (channels.length - 1).toDouble())
                .toDouble(),
            min: 0,
            max: (channels.length - 1).toDouble(),
            divisions: channels.length - 1,
            label: active?.name,
            onChanged: (value) {
              controller.selectChannel(channels[value.round()].id);
            },
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'SPETTRO RF',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const Spacer(),
                    Text(
                      'SQL ${(controller.squelch * 9).round()} · ${(controller.level.value * 100).round()}%',
                      style: TacType.mono(
                        size: 10,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                VuMeter(
                  level: controller.level,
                  transmitting: controller.isTransmitting,
                  receiving: controller.isBusy && !controller.isTransmitting,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 118,
          child: Row(
            children: [
              Expanded(
                child: _SliderCard(
                  label: 'VOLUME',
                  value: '${(controller.volume * 100).round()}%',
                  value2: null,
                  slider: Slider(
                    value: controller.volume,
                    onChanged: (value) {
                      controller.setVolume(value);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _SliderCard(
                  label: 'SQUELCH',
                  value: '${(controller.squelch * 9).round()}',
                  value2: 'di 9',
                  slider: Slider(
                    value: controller.squelch,
                    onChanged: (value) {
                      controller.setSquelch(value);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MonitorCard(
                  onTap: controller.monitorSquelch,
                  color: scheme.tertiary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Card(
          color: scheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TRASMISSIONE',
                        style: TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.8,
                          color: scheme.secondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        controller.isTransmitting
                            ? 'In onda su ${active?.name ?? 'canale'}'
                            : 'Tieni premuto per parlare',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        controller.pttToggleMode || !controller.pttHold
                            ? 'PTT · TOCCA'
                            : 'PTT · HOLD',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  controller.isTransmitting
                      ? Icons.wifi_tethering_rounded
                      : Icons.mic_none_rounded,
                  color: controller.isTransmitting
                      ? scheme.secondary
                      : scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: SwitchListTile(
            value: open,
            onChanged: active == null
                ? null
                : (_) => controller.toggleOpenChannel(active.id),
            secondary: Icon(
              open
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: open ? scheme.primary : scheme.onSurfaceVariant,
            ),
            title: const Text('Canale aperto'),
            subtitle: Text(
              open
                  ? 'Ascolto continuo e PTT a scatto: tocca per parlare senza tenere premuto.'
                  : 'Mantieni ${active?.name ?? 'il canale'} in ascolto e attiva il PTT a scatto.',
            ),
          ),
        ),
      ],
    );
  }
}

class _SliderCard extends StatelessWidget {
  const _SliderCard({
    required this.label,
    required this.value,
    required this.slider,
    this.value2,
  });

  final String label;
  final String value;
  final String? value2;
  final Widget slider;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface,
                    height: 1,
                  ),
                ),
                if (value2 != null) ...[
                  const SizedBox(width: 3),
                  Text(value2!, style: Theme.of(context).textTheme.labelSmall),
                ],
              ],
            ),
            const Spacer(),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: slider,
            ),
          ],
        ),
      ),
    );
  }
}

class _MonitorCard extends StatelessWidget {
  const _MonitorCard({required this.onTap, required this.color});

  final Future<void> Function() onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onTap(),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MONITOR', style: Theme.of(context).textTheme.labelSmall),
              const Spacer(),
              Icon(Icons.hearing_rounded, size: 20, color: color),
              const SizedBox(height: 4),
              Text(
                '6 s',
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OperatorsHeader extends StatelessWidget {
  const _OperatorsHeader({
    required this.controller,
    required this.priority,
    required this.onPriority,
  });

  final RadioController controller;
  final bool priority;
  final VoidCallback onPriority;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Operatori · ${controller.activeMembers.length}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (controller.canDispatch)
          FilterChip(
            selected: priority,
            showCheckmark: false,
            avatar: const Icon(Icons.bolt_rounded, size: 16),
            label: const Text('PRIORITÀ'),
            onSelected: (_) => onPriority(),
          ),
      ],
    );
  }
}

class _ConnectionCard extends StatelessWidget {
  const _ConnectionCard({required this.state, required this.onRetry});

  final RelayConnectionState state;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final connecting =
        state == RelayConnectionState.connecting ||
        state == RelayConnectionState.reconnecting;
    final color = connecting ? scheme.secondary : scheme.error;

    return Card(
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            Icon(
              connecting ? Icons.sync_rounded : Icons.wifi_off_rounded,
              color: color,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    connecting
                        ? 'RICONNESSIONE AL RELAY'
                        : 'RELAY NON RAGGIUNGIBILE',
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.4,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    connecting
                        ? 'La sessione verrà ripristinata automaticamente.'
                        : 'Controlla Tailscale, WiFi e l\'indirizzo del relay.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: connecting ? null : onRetry,
              child: const Text('Riprova'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChannelsCard extends StatelessWidget {
  const _EmptyChannelsCard({required this.onOpenChannels});

  final VoidCallback onOpenChannels;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.radio_rounded, color: scheme.secondary, size: 28),
            const SizedBox(height: 8),
            Text(
              'Nessuna rete configurata',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Crea il primo canale per iniziare a trasmettere.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: onOpenChannels,
              icon: const Icon(Icons.graphic_eq_rounded, size: 18),
              label: const Text('Apri canali'),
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

    return Card(
      color: color.withValues(alpha: 0.10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Row(
          children: [
            Container(width: 3, height: 24, color: color),
            const SizedBox(width: 10),
            Icon(Icons.graphic_eq_rounded, size: 16, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                monitor == null
                    ? 'MON · ${channel.name} in ascolto'
                    : 'MON · $monitor sta parlando su ${channel.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Chiudi canale',
              onPressed: () => controller.toggleOpenChannel(channel.id),
              icon: Icon(Icons.close_rounded, size: 18, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
