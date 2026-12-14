import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_key_sheet.dart';
import '../widgets/connection_badge.dart';
import '../widgets/tac_header.dart';
import '../widgets/tactical_background.dart';
import 'channels_screen.dart';
import 'map_screen.dart';
import 'notification_center_screen.dart';
import 'radio_screen.dart';
import 'recordings_screen.dart';
import 'settings_screen.dart';
import 'sos_screen.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({
    super.key,
    required this.onOpenChat,
    required this.onOpenMap,
    required this.onOpenOperators,
  });

  final VoidCallback onOpenChat;
  final VoidCallback onOpenMap;
  final VoidCallback onOpenOperators;

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final keyed = controller.channels
        .where((channel) => controller.hasChannelKey(channel.id))
        .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'STRUMENTI',
                    style: TacType.mono(
                      size: 8,
                      weight: FontWeight.w700,
                      color: TacColors.dim,
                      letterSpacing: 1.6,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text('Sistema di campo', style: TacType.display(size: 26)),
                ],
              ),
            ),
            ConnectionBadge(
              state: controller.relayState,
              authenticated: controller.authenticated,
              compact: true,
            ),
          ],
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.55,
          children: [
            _ToolTile(
              icon: Icons.graphic_eq_rounded,
              title: 'Canali',
              subtitle: '${controller.channels.length} disponibili',
              onTap: () => _push(context, const ChannelsScreen()),
            ),
            _ToolTile(
              icon: Icons.radio_rounded,
              title: 'Console radio',
              subtitle: 'Volume · squelch · scan',
              onTap: () => _push(
                context,
                _RadioConsole(
                  onOpenChat: onOpenChat,
                  onOpenMap: onOpenMap,
                ),
              ),
            ),
            _ToolTile(
              icon: Icons.download_for_offline_outlined,
              title: 'Mappa offline',
              subtitle: controller.offlineMaps ? 'Solo cache' : 'Scarica aree',
              onTap: () => _push(
                context,
                MapScreen(onOpenChat: onOpenChat),
              ),
            ),
            _ToolTile(
              icon: Icons.record_voice_over_outlined,
              title: 'Registrazioni',
              subtitle: '${controller.recordings.length} file locali',
              onTap: () => _push(context, const RecordingsScreen()),
            ),
            _ToolTile(
              icon: Icons.notifications_none_rounded,
              title: 'Notifiche',
              subtitle: '${controller.unreadNotices} da leggere',
              onTap: () => _push(
                context,
                NotificationCenterScreen(
                  onOpenChannel: (_) => onOpenChat(),
                  onOpenMap: onOpenMap,
                ),
              ),
            ),
            _ToolTile(
              icon: Icons.key_rounded,
              title: 'Chiavi canale',
              subtitle: '$keyed/${controller.channels.length} cifrati',
              onTap: () => showChannelKeySheet(context, controller),
            ),
            _ToolTile(
              icon: Icons.groups_2_outlined,
              title: 'Roster',
              subtitle: '${controller.members.length} online',
              onTap: onOpenOperators,
            ),
            _ToolTile(
              icon: Icons.settings_outlined,
              title: 'Impostazioni',
              subtitle: 'Audio · rete · sicurezza',
              onTap: () => _push(context, const SettingsScreen()),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: TacColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: TacColors.line),
          ),
          child: Column(
            children: [
              _StatRow(
                label: 'COLLEGAMENTO',
                value: controller.isConnected ? 'RELAY ONLINE' : 'NON CONNESSO',
                ok: controller.isConnected,
              ),
              const SizedBox(height: 8),
              _StatRow(
                label: 'POSIZIONE',
                value: controller.locationSharing ? 'CONDIVISA' : 'NON CONDIVISA',
                ok: controller.locationSharing,
              ),
              const SizedBox(height: 8),
              _StatRow(
                label: 'AUDIO',
                value: controller.outputMuted ? 'MUTO' : 'USCITA MULTIMEDIALE',
                ok: !controller.outputMuted,
              ),
              const SizedBox(height: 8),
              _StatRow(
                label: 'RELAY',
                value: controller.session?.server.baseUrl ?? '—',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () => _push(
            context,
            SosScreen(onOpenMap: onOpenMap),
          ),
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              color: TacColors.errorContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: TacColors.red.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.sos_rounded, color: TacColors.red, size: 21),
                const SizedBox(width: 8),
                Text(
                  'EMERGENZA',
                  style: TacType.mono(
                    size: 10,
                    weight: FontWeight.w700,
                    color: TacColors.red,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Center(
          child: Text(
            'TACTICAL RADIO 1.6.0 · FIELD',
            style: TacType.mono(
              size: 7,
              color: TacColors.dim,
              letterSpacing: 1,
            ),
          ),
        ),
      ],
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: TacColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: TacColors.line),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0817211C),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 21, color: TacColors.action),
            const Spacer(),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TacType.display(size: 14),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TacType.mono(size: 6.5, color: TacColors.dim),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({required this.label, required this.value, this.ok});
  final String label;
  final String value;
  final bool? ok;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: TacType.label(size: 7)),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: TacType.mono(
              size: 7.5,
              weight: FontWeight.w700,
              color: ok == null
                  ? TacColors.text
                  : ok!
                  ? TacColors.primary
                  : TacColors.red,
            ),
          ),
        ),
      ],
    );
  }
}

class _RadioConsole extends StatelessWidget {
  const _RadioConsole({
    required this.onOpenChat,
    required this.onOpenMap,
  });

  final VoidCallback onOpenChat;
  final VoidCallback onOpenMap;

  @override
  Widget build(BuildContext context) {
    return TacticalScaffold(
      child: Column(
        children: [
          TacHeader(
            title: 'Console radio',
            subtitle: 'Volume · squelch · monitor',
            showBack: true,
          ),
          Expanded(
            child: RadioScreen(
              onOpenChat: onOpenChat,
              onOpenChannels: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ChannelsScreen(),
                ),
              ),
              onOpenMap: onOpenMap,
            ),
          ),
        ],
      ),
    );
  }
}
