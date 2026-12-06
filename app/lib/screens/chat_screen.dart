import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/message.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_key_sheet.dart';
import '../widgets/connection_badge.dart';
import '../widgets/empty_state.dart';
import '../widgets/tactical_button.dart';
import '../widgets/tac_header.dart';
import 'sos_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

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
    final canSend = controller.isConnected && active != null && hasKey;
    _scheduleScroll(messages);

    return Column(
      children: [
        TacHeader(
          title: 'Chat',
          subtitle: active == null
              ? 'Nessun canale'
              : '${active.name} · ${active.frequency}',
          actions: [
            ConnectionBadge(
              state: controller.relayState,
              authenticated: controller.authenticated,
              compact: true,
            ),
            IconButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SosScreen()),
              ),
              icon: const Icon(Icons.sos_rounded, size: 20),
              color: TacColors.red,
              tooltip: 'SOS',
            ),
          ],
        ),
        if (active != null && !hasKey)
          Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: TacColors.amber.withValues(alpha: 0.06),
              border: Border.all(color: TacColors.amber.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const Icon(Icons.lock_open_rounded, size: 16, color: TacColors.amber),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Chiave canale richiesta per leggere e inviare messaggi.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: TacColors.muted,
                      height: 1.4,
                    ),
                  ),
                ),
                TacticalButton(
                  label: 'Configura',
                  compact: true,
                  onPressed: () => showChannelKeySheet(
                    context,
                    controller,
                    channelId: active.id,
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: active == null
              ? const EmptyState(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'Nessun canale',
                  message: 'Seleziona un canale dalla schermata Radio.',
                )
              : messages.isEmpty
                  ? EmptyState(
                      icon: Icons.lock_outline_rounded,
                      title: 'Canale silenzioso',
                      message:
                          'I messaggi sono cifrati end-to-end con la chiave del canale ${active.name}.',
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final message = messages[index];
                        return _MessageBubble(
                          message: message,
                          showCallsign: index == 0 ||
                              messages[index - 1].fromDeviceId != message.fromDeviceId,
                        );
                      },
                    ),
        ),
        if (canSend)
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _replies.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final reply = _replies[index];
                return GestureDetector(
                  onTap: () => _send(reply),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(
                      color: TacColors.surface2,
                      border: Border.all(color: TacColors.line),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bolt_rounded,
                          size: 12,
                          color: TacColors.amber,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          reply,
                          style: TacType.mono(size: 9, color: TacColors.muted),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        _Composer(
          controller: _text,
          enabled: canSend,
          hasKey: hasKey,
          connected: controller.isConnected,
          onSend: _send,
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.showCallsign});

  final ChatMessage message;
  final bool showCallsign;

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    final width = MediaQuery.sizeOf(context).width * 0.78;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: width),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(11, 8, 11, 7),
        decoration: BoxDecoration(
          color: mine
              ? TacColors.primary.withValues(alpha: 0.09)
              : TacColors.surface2,
          border: Border.all(
            color: mine
                ? TacColors.primary.withValues(alpha: 0.35)
                : TacColors.line,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showCallsign)
              Row(
                children: [
                  Text(
                    mine ? 'TU' : message.fromCallsign,
                    style: TacType.mono(
                      size: 8.5,
                      weight: FontWeight.w700,
                      color: mine ? TacColors.primary : TacColors.amber,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    formatClock(message.sentAt),
                    style: TacType.mono(size: 7.5, color: TacColors.dim),
                  ),
                ],
              ),
            if (showCallsign) const SizedBox(height: 4),
            if (message.decryptFailed)
              Row(
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 14, color: TacColors.amber),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'MESSAGGIO NON DECIFRABILE · CHIAVE MANCANTE',
                      style: TacType.mono(
                        size: 8.5,
                        color: TacColors.amber,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              )
            else
              Text(
                message.text,
                style: TacType.body(size: 13.5, color: TacColors.text, height: 1.4),
              ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Icon(Icons.lock_outline_rounded, size: 8, color: TacColors.dim),
                const SizedBox(width: 3),
                Text(
                  'AES-256',
                  style: TacType.mono(size: 6.5, color: TacColors.dim),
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
    required this.hasKey,
    required this.connected,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool hasKey;
  final bool connected;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final hint = !connected
        ? 'Relay non connesso…'
        : !hasKey
            ? 'Chiave canale richiesta'
            : 'Messaggio cifrato…';
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: TacColors.bgDeep.withValues(alpha: 0.96),
        border: const Border(top: BorderSide(color: TacColors.line)),
      ),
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
              style: TacType.body(size: 13.5),
              decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: enabled ? onSend : null,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: enabled ? TacColors.primary : TacColors.surface2,
                border: Border.all(
                  color: enabled ? TacColors.primary : TacColors.line,
                ),
              ),
              child: Icon(
                Icons.arrow_upward_rounded,
                size: 21,
                color: enabled ? TacColors.black : TacColors.dim,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
