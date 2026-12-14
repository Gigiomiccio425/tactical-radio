import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/member.dart';
import '../state/radio_controller.dart';
import '../widgets/connection_badge.dart';
import '../widgets/empty_state.dart';
import '../widgets/member_sheet.dart';
import 'direct_chat_screen.dart';

class OperatorsScreen extends StatefulWidget {
  const OperatorsScreen({super.key});

  @override
  State<OperatorsScreen> createState() => _OperatorsScreenState();
}

enum _Filter { all, online, map }

class _OperatorsScreenState extends State<OperatorsScreen> {
  final TextEditingController _search = TextEditingController();
  _Filter _filter = _Filter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Member member, String query) {
    if (query.isEmpty) {
      return true;
    }
    return member.callsign.toLowerCase().contains(query) ||
        member.status.label.toLowerCase().contains(query) ||
        member.status.code.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final query = _search.text.trim().toLowerCase();
    final all = [...controller.allMembers]
      ..sort((a, b) {
        if (a.online != b.online) {
          return a.online ? -1 : 1;
        }
        return a.callsign.compareTo(b.callsign);
      });
    final filtered = all.where((member) {
      if (!_matches(member, query)) {
        return false;
      }
      switch (_filter) {
        case _Filter.all:
          return true;
        case _Filter.online:
          return member.online;
        case _Filter.map:
          return member.online && member.location != null;
      }
    }).toList(growable: false);
    final online = all.where((member) => member.online).length;
    final located = all
        .where((member) => member.online && member.location != null)
        .length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OPERATORI',
                      style: TacType.mono(
                        size: 8,
                        weight: FontWeight.w700,
                        color: TacColors.dim,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('Squadra alfa', style: TacType.display(size: 26)),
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
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            style: TacType.body(size: 13.5),
            decoration: InputDecoration(
              hintText: 'Cerca nominativo o stato',
              prefixIcon: const Icon(Icons.search_rounded, size: 19),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded, size: 17),
                    ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              _FilterChip(
                label: 'TUTTI',
                count: all.length,
                active: _filter == _Filter.all,
                onTap: () => setState(() => _filter = _Filter.all),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: 'IN LINEA',
                count: online,
                active: _filter == _Filter.online,
                onTap: () => setState(() => _filter = _Filter.online),
              ),
              const SizedBox(width: 6),
              _FilterChip(
                label: 'IN MAPPA',
                count: located,
                active: _filter == _Filter.map,
                onTap: () => setState(() => _filter = _Filter.map),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyState(
                  icon: Icons.groups_2_outlined,
                  title: 'Nessun operatore',
                  message:
                      'Il roster si popola quando i dispositivi completano il pairing sul relay.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final member = filtered[index];
                    return _OperatorRow(
                      member: member,
                      controller: controller,
                      onTap: () => showMemberSheet(
                        context,
                        controller,
                        member,
                      ),
                      onChat: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DirectChatScreen(
                            peerId: member.deviceId,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: active ? TacColors.text : TacColors.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? TacColors.text : TacColors.line,
          ),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TacType.mono(
                size: 7.5,
                weight: FontWeight.w700,
                color: active ? TacColors.bg : TacColors.muted,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TacType.mono(
                size: 7.5,
                weight: FontWeight.w700,
                color: active ? TacColors.action : TacColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OperatorRow extends StatelessWidget {
  const _OperatorRow({
    required this.member,
    required this.controller,
    required this.onTap,
    required this.onChat,
  });

  final Member member;
  final RadioController controller;
  final VoidCallback onTap;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final color = member.online ? member.status.color : TacColors.dim;
    final distance = member.location == null
        ? 'NO GPS'
        : formatDistance(controller.ownLocation, member.location);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: TacColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: TacColors.line),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0817211C),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(13),
              ),
              alignment: Alignment.center,
              child: Text(
                initials(member.callsign),
                style: TacType.mono(
                  size: 11,
                  weight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 10),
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
                          style: TacType.display(size: 15),
                        ),
                      ),
                      if (member.isCommander || member.isDispatcher) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: member.isCommander
                                ? TacColors.secondaryContainer
                                : const Color(0xFFD9EBEF),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            member.isCommander ? 'CMD' : 'DSP',
                            style: TacType.mono(
                              size: 6,
                              weight: FontWeight.w700,
                              color: member.isCommander
                                  ? TacColors.onSecondaryContainer
                                  : TacColors.blue,
                            ),
                          ),
                        ),
                      ],
                      if (!member.online) ...[
                        const SizedBox(width: 5),
                        Text(
                          'OFFLINE',
                          style: TacType.mono(
                            size: 6,
                            weight: FontWeight.w700,
                            color: TacColors.dim,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${member.status.code} · ${member.online ? member.status.label : relativeTime(member.lastSeenAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TacType.mono(
                          size: 7,
                          color: member.online ? member.status.color : TacColors.dim,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  distance,
                  style: TacType.mono(
                    size: 7,
                    weight: FontWeight.w700,
                    color: TacColors.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  member.battery == null ? '—' : '${member.battery}%',
                  style: TacType.mono(size: 7, color: TacColors.dim),
                ),
              ],
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onChat,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: TacColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.forum_rounded,
                  size: 16,
                  color: TacColors.action,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
