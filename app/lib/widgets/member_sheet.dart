import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';
import '../screens/direct_chat_screen.dart';
import '../state/radio_controller.dart';
import 'member_avatar.dart';
import 'status_pill.dart';
import 'tactical_button.dart';

Future<void> showMemberSheet(
  BuildContext context,
  RadioController controller,
  Member member,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: TacColors.surface,
    builder: (context) => _MemberSheet(
      controller: controller,
      member: member,
    ),
  );
}

class _MemberSheet extends StatelessWidget {
  const _MemberSheet({
    required this.controller,
    required this.member,
  });

  final RadioController controller;
  final Member member;

  @override
  Widget build(BuildContext context) {
    final distance = formatDistance(controller.ownLocation, member.location);
    final bearing = formatBearing(controller.ownLocation, member.location);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                MemberAvatar(member: member, size: 62),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.callsign,
                        style: TacType.display(size: 30, letterSpacing: 1.4),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          StatusPill(status: member.status),
                          const SizedBox(width: 8),
                          Text(
                            member.roleLabel,
                            style: TacType.label(size: 8),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: TacColors.muted,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(
                  member.online ? Icons.circle : Icons.circle_outlined,
                  size: 7,
                  color: member.online ? TacColors.primary : TacColors.dim,
                ),
                const SizedBox(width: 6),
                Text(
                  member.online ? 'IN LINEA' : 'ULTIMO CONTATTO ${relativeTime(member.lastSeenAt).toUpperCase()}',
                  style: TacType.mono(
                    size: 8.5,
                    color: member.online ? TacColors.primary : TacColors.muted,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: _Stat(label: 'DISTANZA', value: distance)),
                Expanded(child: _Stat(label: 'ROTTA', value: bearing)),
                Expanded(
                  child: _Stat(
                    label: 'BATTERIA',
                    value: member.battery == null ? '—' : '${member.battery}%',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Stat(
              label: 'ULTIMO AGGIORNAMENTO',
              value: formatDateTime(member.lastSeenAt),
              small: true,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: TacticalButton(
                    label: 'Copia nominativo',
                    icon: Icons.copy_rounded,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: member.callsign));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Nominativo copiato.')),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TacticalButton(
                    label: 'Chat diretta',
                    icon: Icons.chat_bubble_outline_rounded,
                    variant: TacticalButtonVariant.primary,
                    onPressed: () {
                      final navigator = Navigator.of(context);
                      navigator.pop();
                      navigator.push(
                        MaterialPageRoute<void>(
                          builder: (_) => DirectChatScreen(
                            peerId: member.deviceId,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.small = false});

  final String label;
  final String value;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TacType.label(size: 7.5)),
        const SizedBox(height: 4),
        Text(
          value.toUpperCase(),
          style: TacType.mono(
            size: small ? 9.5 : 13,
            weight: FontWeight.w700,
            color: TacColors.text,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}
