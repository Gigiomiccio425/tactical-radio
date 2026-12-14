import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/message.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_selector.dart';
import '../widgets/connection_badge.dart';
import '../widgets/empty_state.dart';
import '../widgets/member_avatar.dart';
import 'direct_chat_screen.dart';
import 'sos_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.onOpenMap});

  final VoidCallback? onOpenMap;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode();
  String? _lastMessageId;

  static const _replies = [
    '10-4',
    'In posizione',
    'Richiedo supporto',
    'Movimento',
    'Contatto',
  ];

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send([String? quick]) async {
    final controller = context.read<RadioController>();
    final message = (quick ?? _text.text).trim();
    if (message.isEmpty) {
      return;
    }
    if (quick == null) {
      _text.clear();
    }
    await controller.sendChatMessage(message);
    if (mounted) {
      _focus.requestFocus();
    }
  }

  void _scheduleScroll(List<ChatMessage> messages) {
    final lastId = messages.isEmpty ? null : messages.last.id;
    if (lastId == _lastMessageId) {
      return;
    }
    _lastMessageId = lastId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) {
        return;
      }
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    });
  }

  void _openDirectPicker(BuildContext context, RadioController controller) {
    final peers =
        controller.members
            .where((member) => member.deviceId != controller.myId)
            .toList()
          ..sort((a, b) => a.callsign.compareTo(b.callsign));
    final navigator = Navigator.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: TacColors.surface,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: (140 + peers.length * 58).clamp(240, 430).toDouble(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CHAT DIRETTA',
                  style: TacType.mono(
                    size: 8,
                    weight: FontWeight.w700,
                    color: TacColors.dim,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text('Scegli operatore', style: TacType.display(size: 22)),
                const SizedBox(height: 3),
                Text(
                  'Solo il dispositivo scelto riceve messaggi e voce.',
                  style: TacType.body(size: 11, color: TacColors.muted),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: peers.isEmpty
                      ? const EmptyState(
                          icon: Icons.person_off_outlined,
                          title: 'Nessun operatore',
                          message:
                              'Nessun altro operatore è in linea sul relay.',
                        )
                      : ListView.separated(
                          itemCount: peers.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final member = peers[index];
                            return GestureDetector(
                              onTap: () {
                                navigator.pop();
                                navigator.push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DirectChatScreen(
                                      peerId: member.deviceId,
                                    ),
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: TacColors.surface2,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: TacColors.line),
                                ),
                                child: Row(
                                  children: [
                                    MemberAvatar(member: member, size: 36),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            member.callsign,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TacType.display(size: 14),
                                          ),
                                          Text(
                                            member.online
                                                ? '${member.status.code} · ${member.status.label}'
                                                : 'OFFLINE',
                                            style: TacType.mono(
                                              size: 7,
                                              color: member.online
                                                  ? member.status.color
                                                  : TacColors.dim,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (controller.directUnreadFor(
                                          member.deviceId,
                                        ) >
                                        0)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: TacColors.action,
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          '${controller.directUnreadFor(member.deviceId)}',
                                          style: TacType.mono(
                                            size: 7,
                                            weight: FontWeight.w700,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                      color: TacColors.muted,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final active = controller.activeChannel;
    final messages = controller.activeMessages;
    final hasKey = active != null && controller.hasChannelKey(active.id);
    final canSend = controller.isConnected && active != null;
    _scheduleScroll(messages);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CHAT DI CANALE',
                      style: TacType.mono(
                        size: 8,
                        weight: FontWeight.w700,
                        color: TacColors.dim,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('Messaggi', style: TacType.display(size: 26)),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Chat diretta',
                onPressed: () => _openDirectPicker(context, controller),
                icon: Badge(
                  isLabelVisible: controller.directUnreadTotal > 0,
                  backgroundColor: TacColors.action,
                  label: Text('${controller.directUnreadTotal}'),
                  child: const Icon(Icons.person_add_alt_1_rounded),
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
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GestureDetector(
            onTap: controller.channels.isEmpty
                ? null
                : () => showChannelPicker(context, controller),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
              decoration: BoxDecoration(
                color: TacColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: TacColors.line),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: controller
                          .channelColor(active?.id)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.forum_rounded,
                      size: 18,
                      color: controller.channelColor(active?.id),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          active?.name ?? 'Nessun canale',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TacType.display(size: 15),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          active == null
                              ? 'Seleziona un canale'
                              : '${active.frequency} · ${hasKey ? 'cifrato AES' : 'aperto'} · '
                                    '${controller.activeMembers.length} operatori',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TacType.mono(size: 7, color: TacColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    hasKey ? Icons.lock_rounded : Icons.lock_open_rounded,
                    size: 15,
                    color: hasKey ? TacColors.primary : TacColors.dim,
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.expand_more_rounded,
                    size: 18,
                    color: TacColors.muted,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: messages.isEmpty
              ? EmptyState(
                  icon: Icons.forum_outlined,
                  title: 'Nessun messaggio',
                  message: active == null
                      ? 'Seleziona un canale per iniziare.'
                      : 'Scrivi il primo messaggio su ${active.name}.',
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    final previous = index == 0 ? null : messages[index - 1];
                    final showSender =
                        previous == null ||
                        previous.fromDeviceId != message.fromDeviceId ||
                        message.sentAt.difference(previous.sentAt).inMinutes >
                            3;
                    return _MessageBubble(
                      message: message,
                      showSender: showSender,
                    );
                  },
                ),
        ),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _replies.length,
            separatorBuilder: (_, __) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              final reply = _replies[index];
              return GestureDetector(
                onTap: canSend ? () => _send(reply) : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: TacColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: TacColors.line),
                  ),
                  child: Text(
                    reply,
                    style: TacType.mono(
                      size: 7,
                      weight: FontWeight.w500,
                      color: TacColors.muted,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            children: [
              _RoundIcon(
                icon: Icons.my_location_rounded,
                color: TacColors.primary,
                onTap: controller.sendLocationNow,
              ),
              const SizedBox(width: 6),
              _RoundIcon(
                icon: Icons.sos_rounded,
                color: TacColors.red,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SosScreen(onOpenMap: widget.onOpenMap),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: TacColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: TacColors.line),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _text,
                          focusNode: _focus,
                          enabled: canSend,
                          minLines: 1,
                          maxLines: 3,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          style: TacType.body(size: 13.5),
                          decoration: InputDecoration(
                            hintText: canSend
                                ? 'Messaggio su ${active.name}…'
                                : 'Canale non disponibile',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: canSend ? () => _send() : null,
                        child: Container(
                          width: 38,
                          height: 38,
                          margin: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: canSend
                                ? TacColors.action
                                : TacColors.surfaceContainerHighest,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.send_rounded,
                            size: 17,
                            color: canSend ? Colors.white : TacColors.dim,
                          ),
                        ),
                      ),
                    ],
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

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.showSender});

  final ChatMessage message;
  final bool showSender;

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    final isPosition = message.text.startsWith('POSIZIONE ');
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        margin: EdgeInsets.only(
          top: showSender ? 10 : 2,
          left: mine ? 42 : 0,
          right: mine ? 0 : 42,
        ),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (showSender)
              Padding(
                padding: const EdgeInsets.only(bottom: 3, left: 2, right: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!mine) ...[
                      Text(
                        message.fromCallsign,
                        style: TacType.mono(
                          size: 7,
                          weight: FontWeight.w700,
                          color: TacColors.muted,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      formatClock(message.sentAt),
                      style: TacType.mono(size: 6.5, color: TacColors.dim),
                    ),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: mine ? TacColors.secondaryContainer : TacColors.surface,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(mine ? 16 : 4),
                  topRight: Radius.circular(mine ? 4 : 16),
                  bottomLeft: const Radius.circular(16),
                  bottomRight: const Radius.circular(16),
                ),
                border: Border.all(
                  color: mine
                      ? TacColors.action.withValues(alpha: 0.22)
                      : TacColors.line,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isPosition)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.my_location_rounded,
                            size: 13,
                            color: TacColors.primary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'POSIZIONE CONDIVISA',
                            style: TacType.mono(
                              size: 6.5,
                              weight: FontWeight.w700,
                              color: TacColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (message.decryptFailed)
                    Text(
                      'Messaggio cifrato · chiave mancante',
                      style: TacType.body(
                        size: 12,
                        color: TacColors.red,
                        weight: FontWeight.w500,
                      ),
                    )
                  else
                    Text(
                      message.text,
                      style: TacType.body(
                        size: 12.5,
                        color: mine
                            ? TacColors.onSecondaryContainer
                            : TacColors.text,
                        height: 1.4,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: TacColors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: TacColors.line),
        ),
        child: Icon(icon, size: 18, color: color),
      ),
    );
  }
}
