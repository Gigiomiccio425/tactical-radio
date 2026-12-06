import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';
import '../state/radio_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_sheet.dart';
import '../widgets/section_label.dart';
import '../widgets/status_pill.dart';
import '../widgets/tactical_card.dart';
import '../widgets/tac_header.dart';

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
    final others = members.where((member) => member.deviceId != controller.myId).toList();
    final me = controller.me;
    final online = members.where((member) => member.online).length;

    return Column(
      children: [
        TacHeader(
          title: 'Squadra',
          subtitle: '$online online · ${members.length} operatori',
          actions: [
            IconButton(
              onPressed: controller.sendLocationNow,
              icon: const Icon(Icons.my_location_rounded, size: 19),
              color: TacColors.primary,
              tooltip: 'Invia posizione',
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 96),
            children: [
              const SectionLabel('Il mio stato'),
              const SizedBox(height: 8),
              if (me != null)
                TacticalCard(
                  padding: const EdgeInsets.all(14),
                  accent: TacticalStatus.inService.color,
                  child: Row(
                    children: [
                      MemberAvatar(member: me, size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  me.callsign,
                                  style: TacType.display(size: 23, letterSpacing: 1),
                                ),
                                const SizedBox(width: 7),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                  color: TacColors.primaryDim,
                                  child: Text(
                                    'TU',
                                    style: TacType.mono(
                                      size: 6.5,
                                      weight: FontWeight.w700,
                                      color: TacColors.black,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                StatusPill(status: controller.myStatus),
                                const SizedBox(width: 7),
                                Text(
                                  controller.isCommander ? 'COMANDANTE' : 'OPERATORE',
                                  style: TacType.label(size: 7.5),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      ConnectionDot(connected: controller.isConnected),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              _StatusSelector(
                selected: controller.myStatus,
                onSelected: controller.setStatus,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Expanded(child: SectionLabel('Operatori')),
                  Text(
                    'TOC PER DETTAGLI',
                    style: TacType.label(size: 7),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (others.isEmpty)
                const EmptyState(
                  icon: Icons.groups_2_outlined,
                  title: 'Nessun altro operatore',
                  message:
                      'Il team comparirà qui quando i dispositivi completeranno il pairing sul relay.',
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
                        onMessage: onOpenChat,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Center(
                child: Text(
                  'PRESENZA E POSIZIONE AGGIORNATE DAL RELAY',
                  style: TacType.mono(
                    size: 7.5,
                    color: TacColors.dim,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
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
      spacing: 6,
      runSpacing: 6,
      children: TacticalStatus.values.map((status) {
        final active = status == selected;
        return GestureDetector(
          onTap: () => onSelected(status),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: active
                  ? status.color.withValues(alpha: 0.10)
                  : TacColors.surface.withValues(alpha: 0.5),
              border: Border.all(
                color: active ? status.color.withValues(alpha: 0.7) : TacColors.line,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: status.color),
                ),
                const SizedBox(width: 5),
                Text(
                  status.code.toUpperCase(),
                  style: TacType.mono(
                    size: 7.5,
                    weight: FontWeight.w700,
                    color: active ? status.color : TacColors.muted,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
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
    final distance = formatDistance(controller.ownLocation, member.location);
    return TacticalCard(
      onTap: onTap,
      padding: const EdgeInsets.all(11),
      accent: member.online ? member.status.color : TacColors.line,
      child: Row(
        children: [
          MemberAvatar(member: member, size: 40),
          const SizedBox(width: 11),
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
                        style: TacType.display(size: 19, letterSpacing: 0.8),
                      ),
                    ),
                    if (member.isCommander) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.military_tech_rounded, size: 14, color: TacColors.amber),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    StatusPill(status: member.status, compact: true),
                    const SizedBox(width: 7),
                    Text(
                      member.online ? 'ORA' : relativeTime(member.lastSeenAt),
                      style: TacType.mono(
                        size: 7.5,
                        color: member.online ? TacColors.primary : TacColors.dim,
                      ),
                    ),
                    if (member.location != null) ...[
                      const SizedBox(width: 7),
                      Text(
                        distance,
                        style: TacType.mono(size: 7.5, color: TacColors.muted),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Icon(
                member.online ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                size: 14,
                color: member.online ? TacColors.primary : TacColors.dim,
              ),
              if (member.battery != null) ...[
                const SizedBox(height: 4),
                Text(
                  '${member.battery}%',
                  style: TacType.mono(
                    size: 8,
                    color: member.battery! < 20 ? TacColors.red : TacColors.muted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, size: 17, color: TacColors.dim),
        ],
      ),
    );
  }
}

class ConnectionDot extends StatelessWidget {
  const ConnectionDot({super.key, required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: connected ? TacColors.primary : TacColors.dim,
        boxShadow: connected
            ? [BoxShadow(color: TacColors.primary.withValues(alpha: 0.5), blurRadius: 6)]
            : null,
      ),
    );
  }
}
