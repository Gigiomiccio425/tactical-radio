import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';

import '../core/format.dart';
import '../models/member.dart';
import '../state/radio_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_sheet.dart';
import '../widgets/status_pill.dart';

class TeamScreen extends StatelessWidget {
  const TeamScreen({super.key, required this.onOpenChat});

  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final members = [...controller.members]
      ..sort((a, b) {
        if (a.deviceId == controller.myId) return -1;
        if (b.deviceId == controller.myId) return 1;
        if (a.online != b.online) return a.online ? -1 : 1;
        return a.callsign.compareTo(b.callsign);
      });
    final others = members
        .where((member) => member.deviceId != controller.myId)
        .toList();
    final me = controller.me;
    final online = members.where((member) => member.online).length;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text('Il mio stato', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (me != null)
          _MyStatusCard(controller: controller, member: me)
        else
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_off_outlined),
              title: const Text('Profilo non disponibile'),
              subtitle: const Text(
                'Completa il pairing con il relay per vederti nella squadra.',
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text('Stato operativo', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        _StatusSelector(
          selected: controller.myStatus,
          onSelected: controller.setStatus,
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: controller.sendLocationNow,
            icon: const Icon(Icons.my_location_rounded, size: 18),
            label: const Text('Invia posizione'),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(
                'Operatori · ${others.length}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            Text(
              '$online online',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Tocca un operatore per i dettagli',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        if (others.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: EmptyState(
                icon: Icons.groups_2_outlined,
                title: 'Nessun altro operatore',
                message: 'Il team comparirà qui quando i dispositivi completeranno il pairing sul relay.',
              ),
            ),
          )
        else
          ...others.map(
            (member) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MemberRow(
                member: member,
                controller: controller,
                onTap: () => showMemberSheet(
                  context,
                  controller,
                  member,
                ),
              ),
            ),
          ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            'Presenza e posizione aggiornate dal relay',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _MyStatusCard extends StatelessWidget {
  const _MyStatusCard({required this.controller, required this.member});

  final RadioController controller;
  final Member member;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MemberAvatar(member: member, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          member.callsign,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'TU',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (member.isDispatch) ...[
                        const SizedBox(width: 4),
                        Icon(
                          member.isCommander
                              ? Icons.military_tech_rounded
                              : Icons.support_agent_rounded,
                          size: 15,
                          color: member.isCommander
                              ? scheme.secondary
                              : TacColors.blue,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusPill(status: controller.myStatus),
                      Text(
                        controller.myStatus.label,
                        style: theme.textTheme.labelSmall,
                      ),
                      Text(
                        controller.isCommander
                            ? 'Comandante'
                            : (controller.isDispatcher
                                  ? 'Dispatcher'
                                  : 'Operatore'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: controller.isConnected
                  ? 'Collegato al relay'
                  : 'Relay non collegato',
              child: ConnectionDot(connected: controller.isConnected),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusSelector extends StatelessWidget {
  const _StatusSelector({required this.selected, required this.onSelected});

  final TacticalStatus selected;
  final ValueChanged<TacticalStatus> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: TacticalStatus.values.map((status) {
        return Tooltip(
          message: status.label,
          child: ChoiceChip(
            selected: status == selected,
            showCheckmark: false,
            avatar: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: status.color,
              ),
            ),
            label: Text(status.code.toUpperCase()),
            onSelected: (_) => onSelected(status),
          ),
        );
      }).toList(),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.controller,
    required this.onTap,
  });

  final Member member;
  final RadioController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final distance = formatDistance(controller.ownLocation, member.location);
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: member.online
              ? member.status.color.withValues(alpha: 0.35)
              : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
        leading: MemberAvatar(member: member, size: 40),
        title: Row(
          children: [
            Flexible(
              child: Text(
                member.callsign,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (member.isDispatch) ...[
              const SizedBox(width: 6),
              Icon(
                member.isCommander
                    ? Icons.military_tech_rounded
                    : Icons.support_agent_rounded,
                size: 15,
                color: member.isCommander ? scheme.secondary : TacColors.blue,
              ),
            ],
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusPill(status: member.status, compact: true),
              Text(
                member.online ? 'ora' : relativeTime(member.lastSeenAt),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: member.online
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
              ),
              if (member.location != null)
                Text(distance, style: theme.textTheme.labelSmall),
            ],
          ),
        ),
        trailing: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Icon(
              member.online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
              size: 16,
              color: member.online ? scheme.primary : scheme.onSurfaceVariant,
            ),
            if (member.battery != null) ...[
              const SizedBox(height: 4),
              Text(
                '${member.battery}%',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: member.battery! < 20
                      ? scheme.error
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ConnectionDot extends StatelessWidget {
  const ConnectionDot({super.key, required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: connected ? scheme.primary : scheme.outline,
        boxShadow: connected
            ? [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.5),
                  blurRadius: 6,
                ),
              ]
            : null,
      ),
    );
  }
}
