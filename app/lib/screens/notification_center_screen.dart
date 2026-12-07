import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/radio_notice.dart';
import '../state/radio_controller.dart';
import '../widgets/section_label.dart';
import '../widgets/tac_header.dart';
import '../widgets/tactical_background.dart';

class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({
    super.key,
    this.onOpenChannel,
    this.onOpenMap,
  });

  final ValueChanged<String>? onOpenChannel;
  final VoidCallback? onOpenMap;

  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  RadioNoticeKind? _filter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<RadioController>().markNoticesRead();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final all = controller.notices;
    final notices = _filter == null
        ? all
        : all
              .where(
                (notice) =>
                    notice.kind == _filter ||
                    (_filter == RadioNoticeKind.system &&
                        notice.kind == RadioNoticeKind.channel),
              )
              .toList(growable: false);
    final sosCount = all
        .where((notice) => notice.kind == RadioNoticeKind.sos)
        .length;
    final trafficCount = all
        .where((notice) => notice.kind == RadioNoticeKind.message)
        .length;

    return TacticalScaffold(
      child: Column(
        children: [
          TacHeader(
            title: 'Centro notifiche',
            subtitle: '${all.length} eventi · ${sosCount} SOS',
            showBack: true,
            actions: [
              if (all.isNotEmpty)
                IconButton(
                  onPressed: () => _confirmClear(controller),
                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                  color: TacColors.muted,
                  tooltip: 'Svuota notifiche',
                ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _FilterChip(
                      label: 'TUTTI',
                      count: all.length,
                      active: _filter == null,
                      onTap: () => setState(() => _filter = null),
                    ),
                    _FilterChip(
                      label: 'SOS',
                      count: sosCount,
                      active: _filter == RadioNoticeKind.sos,
                      color: TacColors.red,
                      onTap: () =>
                          setState(() => _filter = RadioNoticeKind.sos),
                    ),
                    _FilterChip(
                      label: 'TRAFFICO',
                      count: trafficCount,
                      active: _filter == RadioNoticeKind.message,
                      color: TacColors.primary,
                      onTap: () =>
                          setState(() => _filter = RadioNoticeKind.message),
                    ),
                    _FilterChip(
                      label: 'SISTEMA',
                      count: all
                          .where(
                            (notice) =>
                                notice.kind == RadioNoticeKind.system ||
                                notice.kind == RadioNoticeKind.channel,
                          )
                          .length,
                      active: _filter == RadioNoticeKind.system,
                      color: TacColors.amber,
                      onTap: () =>
                          setState(() => _filter = RadioNoticeKind.system),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const SectionLabel('Registro eventi'),
                const SizedBox(height: 8),
                if (notices.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: TacColors.surface.withValues(alpha: 0.7),
                      border: Border.all(color: TacColors.line),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.notifications_none_rounded,
                          size: 30,
                          color: TacColors.dim,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'NESSUN EVENTO',
                          style: TacType.display(size: 18, letterSpacing: 1.4),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'SOS, messaggi e cambi di collegamento compaiono qui.',
                          textAlign: TextAlign.center,
                          style: TacType.body(
                            size: 11.5,
                            color: TacColors.muted,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...notices.map(
                    (notice) => Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: _NoticeTile(
                        notice: notice,
                        onTap: () => _open(notice),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _open(RadioNotice notice) {
    if (notice.kind == RadioNoticeKind.sos) {
      Navigator.of(context).pop();
      widget.onOpenMap?.call();
      return;
    }
    final channelId = notice.channelId;
    if (notice.kind == RadioNoticeKind.message && channelId != null) {
      context.read<RadioController>().selectChannel(channelId);
      Navigator.of(context).pop();
      widget.onOpenChannel?.call(channelId);
    }
  }

  Future<void> _confirmClear(RadioController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Svuotare il centro notifiche?'),
        content: const Text('Il registro eventi locale verrà cancellato.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Svuota'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.clearNotices();
    }
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.active,
    required this.onTap,
    this.color = TacColors.primary,
  });

  final String label;
  final int count;
  final bool active;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.12) : Colors.transparent,
          border: Border.all(color: active ? color : TacColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TacType.mono(
                size: 8,
                weight: FontWeight.w700,
                color: active ? color : TacColors.dim,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TacType.mono(
                size: 8,
                color: active ? color : TacColors.dim,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeTile extends StatelessWidget {
  const _NoticeTile({required this.notice, required this.onTap});

  final RadioNotice notice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
        decoration: BoxDecoration(
          color: TacColors.surface.withValues(alpha: notice.read ? 0.65 : 0.94),
          border: Border.all(
            color: notice.read
                ? TacColors.line
                : notice.color.withValues(alpha: 0.55),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 30,
              height: 30,
              color: notice.color.withValues(alpha: 0.1),
              child: Icon(notice.icon, size: 15, color: notice.color),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          notice.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TacType.mono(
                            size: 9.5,
                            weight: FontWeight.w700,
                            color: notice.read
                                ? TacColors.muted
                                : TacColors.text,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      Text(
                        relativeTime(notice.at),
                        style: TacType.mono(size: 7, color: TacColors.dim),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    notice.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TacType.body(
                      size: 11.5,
                      color: notice.read ? TacColors.dim : TacColors.muted,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            if (!notice.read)
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.only(left: 7, top: 5),
                color: notice.color,
              ),
          ],
        ),
      ),
    );
  }
}
