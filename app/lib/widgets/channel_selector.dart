import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/tactical_channel.dart';
import '../state/radio_controller.dart';
import 'tactical_card.dart';

class ChannelSelector extends StatelessWidget {
  const ChannelSelector({super.key, required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    final channels = controller.channels;
    final active = controller.activeChannel;
    final index = active == null
        ? -1
        : channels.indexWhere((channel) => channel.id == active.id);
    final hasKey = active != null && controller.hasChannelKey(active.id);

    return TacticalCard(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      accent: controller.channelColor(active?.id),
      onTap: channels.isEmpty
          ? null
          : () => showChannelPicker(context, controller),
      child: Row(
        children: [
          _StepButton(
            icon: Icons.chevron_left_rounded,
            enabled: channels.length > 1,
            onTap: () => _step(controller, -1),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  active == null
                      ? 'NESSUN CANALE'
                      : 'CH ${(index + 1).toString().padLeft(2, '0')} · CANALE ATTIVO',
                  style: TacType.label(size: 8.5),
                ),
                const SizedBox(height: 4),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.12),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: Text(
                    active?.name ?? '—',
                    key: ValueKey(active?.id),
                    style: TacType.display(size: 34, letterSpacing: 2.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      active?.frequency ?? '---.---',
                      style: TacType.mono(
                        size: 11,
                        color: TacColors.amber,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      hasKey
                          ? Icons.lock_outline_rounded
                          : Icons.lock_open_rounded,
                      size: 12,
                      color: hasKey ? TacColors.primary : TacColors.muted,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      hasKey ? 'E2EE' : 'APERTO',
                      style: TacType.mono(
                        size: 7.5,
                        weight: FontWeight.w700,
                        color: hasKey ? TacColors.primary : TacColors.muted,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _StepButton(
            icon: Icons.chevron_right_rounded,
            enabled: channels.length > 1,
            onTap: () => _step(controller, 1),
          ),
        ],
      ),
    );
  }

  void _step(RadioController controller, int delta) {
    final channels = controller.channels;
    if (channels.length < 2) {
      return;
    }
    final current = controller.activeChannelId;
    final index = current == null
        ? 0
        : channels.indexWhere((channel) => channel.id == current);
    final next = ((index < 0 ? 0 : index) + delta) % channels.length;
    controller.selectChannel(channels[next].id);
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: enabled ? onTap : null,
      icon: Icon(icon, size: 24),
      color: TacColors.muted,
      disabledColor: TacColors.line,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 54),
    );
  }
}

Future<void> showChannelPicker(
  BuildContext context,
  RadioController controller,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: TacColors.surface,
    builder: (context) => _ChannelPickerSheet(controller: controller),
  );
}

class _ChannelPickerSheet extends StatelessWidget {
  const _ChannelPickerSheet({required this.controller});

  final RadioController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final channels = controller.channels;
        return SafeArea(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 560),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                  child: Row(
                    children: [
                      Text(
                        'CANALI',
                        style: TacType.display(size: 24, letterSpacing: 2),
                      ),
                      const Spacer(),
                      Text(
                        '${channels.length} DISPONIBILI',
                        style: TacType.label(size: 8),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: TacColors.line),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: channels.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final channel = channels[index];
                      final active = channel.id == controller.activeChannelId;
                      final hasKey = controller.hasChannelKey(channel.id);
                      return _ChannelTile(
                        channel: channel,
                        color: controller.channelColor(channel.id),
                        active: active,
                        hasKey: hasKey,
                        unread: controller.unreadFor(channel.id),
                        onTap: () {
                          controller.selectChannel(channel.id);
                          Navigator.of(context).pop();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.channel,
    required this.color,
    required this.active,
    required this.hasKey,
    required this.unread,
    required this.onTap,
  });

  final TacticalChannel channel;
  final Color color;
  final bool active;
  final bool hasKey;
  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: active ? 0.08 : 0.02),
          border: Border.all(
            color: active ? color.withValues(alpha: 0.7) : TacColors.line,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 34,
              color: color.withValues(alpha: active ? 1 : 0.5),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    channel.name,
                    style: TacType.display(size: 19, letterSpacing: 1),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    channel.frequency,
                    style: TacType.mono(size: 9.5, color: TacColors.amber),
                  ),
                ],
              ),
            ),
            if (unread > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: TacColors.amber,
                child: Text(
                  '$unread',
                  style: TacType.mono(
                    size: 8,
                    weight: FontWeight.w700,
                    color: TacColors.black,
                  ),
                ),
              ),
            const SizedBox(width: 10),
            Icon(
              hasKey ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
              size: 15,
              color: hasKey ? TacColors.primary : TacColors.muted,
            ),
            if (active) ...[
              const SizedBox(width: 8),
              Icon(Icons.check_rounded, size: 17, color: color),
            ],
          ],
        ),
      ),
    );
  }
}
