import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../models/message.dart';
import '../state/radio_controller.dart';
import '../widgets/connection_badge.dart';
import '../widgets/empty_state.dart';
import 'sos_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, this.onOpenMap});

  /// Apre la scheda mappa dalla schermata SOS.
  final VoidCallback? onOpenMap;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();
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
    final sent = await controller.sendChatMessage(message);
    if (!sent && mounted) {
      // The controller exposes the failure through the global notice banner.
      FocusScope.of(context).unfocus();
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
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final active = controller.activeChannel;
    final messages = controller.activeMessages;
    final hasKey = active != null && controller.hasChannelKey(active.id);
    final canSend = controller.isConnected && active != null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    _scheduleScroll(messages);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 6, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      active?.name ?? 'Nessun canale',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      active == null
                          ? 'Seleziona un canale dalla Radio'
                          : '${active.frequency} · ${hasKey ? 'AES-256' : 'APERTO'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              ConnectionBadge(
                state: controller.relayState,
                authenticated: controller.authenticated,
                compact: true,
              ),
              IconButton(
                tooltip: 'Invia posizione in chat',
                onPressed: controller.sendLocationNow,
                icon: const Icon(Icons.my_location_rounded, size: 20),
                color: scheme.secondary,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                tooltip: 'SOS',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SosScreen(onOpenMap: widget.onOpenMap),
                  ),
                ),
                icon: const Icon(Icons.sos_rounded, size: 20),
                color: scheme.error,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: active == null
              ? const EmptyState(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'Nessun canale',
                  message: 'Scegli un canale dalla schermata Radio per aprire la chat.',
                )
              : messages.isEmpty
              ? EmptyState(
                  icon: Icons.forum_outlined,
                  title: 'Canale silenzioso',
                  message:
                      'Scrivi il primo messaggio su ${active.name} per aprire il traffico.',
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[index];
                    return _MessageBubble(
                      message: message,
                      encrypted: hasKey,
                      showCallsign:
                          index == 0 ||
                          messages[index - 1].fromDeviceId !=
                              message.fromDeviceId,
                    );
                  },
                ),
        ),
        if (canSend)
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _replies.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final reply = _replies[index];
                return ActionChip(
                  avatar: Icon(
                    Icons.bolt_rounded,
                    size: 16,
                    color: scheme.secondary,
                  ),
                  label: Text(reply),
                  onPressed: () => _send(reply),
                );
              },
            ),
          ),
        _Composer(
          controller: _text,
          enabled: canSend,
          connected: controller.isConnected,
          onSend: _send,
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.showCallsign,
    required this.encrypted,
  });

  final ChatMessage message;
  final bool showCallsign;
  final bool encrypted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mine = message.isMine;
    final width = MediaQuery.sizeOf(context).width * 0.8;
    final bubbleColor = mine
        ? scheme.primaryContainer
        : scheme.surfaceContainerHigh;
    final onBubble = mine ? scheme.onPrimaryContainer : scheme.onSurface;
    final muted = mine
        ? scheme.onPrimaryContainer.withValues(alpha: 0.7)
        : scheme.onSurfaceVariant;
    final radius = Radius.circular(18);
    final small = Radius.circular(6);

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: width),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: radius,
            topRight: radius,
            bottomLeft: mine ? radius : small,
            bottomRight: mine ? small : radius,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showCallsign)
              Row(
                children: [
                  Flexible(
                    child: Text(
                      mine ? 'Tu' : message.fromCallsign,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: mine ? onBubble : scheme.secondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatClock(message.sentAt),
                    style: theme.textTheme.labelSmall?.copyWith(color: muted),
                  ),
                ],
              ),
            if (showCallsign) const SizedBox(height: 4),
            if (message.decryptFailed)
              Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: scheme.error,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'Messaggio non decifrabile · chiave mancante',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.error,
                      ),
                    ),
                  ),
                ],
              )
            else
              Text(
                message.text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: onBubble,
                  height: 1.35,
                ),
              ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(
                  encrypted
                      ? Icons.lock_outline_rounded
                      : Icons.lock_open_rounded,
                  size: 12,
                  color: muted,
                ),
                const SizedBox(width: 4),
                Text(
                  encrypted ? 'AES-256' : 'Aperto',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 9,
                    color: muted,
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

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.connected,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool connected;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hint = !connected ? 'Relay non connesso…' : 'Messaggio al canale…';
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) {
                    if (enabled) {
                      onSend();
                    }
                  },
                  decoration: InputDecoration(
                    hintText: hint,
                    isDense: true,
                    filled: true,
                    fillColor: scheme.surfaceContainerHighest,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide(color: scheme.primary),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: enabled ? onSend : null,
                icon: const Icon(Icons.arrow_upward_rounded, size: 21),
                style: IconButton.styleFrom(
                  fixedSize: const Size(48, 48),
                  minimumSize: const Size(48, 48),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
