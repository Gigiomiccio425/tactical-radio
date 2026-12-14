import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/message.dart';
import '../state/radio_controller.dart';
import '../widgets/member_avatar.dart';
import '../widgets/status_pill.dart';

class DirectChatScreen extends StatefulWidget {
  const DirectChatScreen({super.key, required this.peerId});

  final String peerId;

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final TextEditingController _text = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode();
  late final RadioController _controller;
  String? _lastMessageId;

  static const _replies = [
    '10-4',
    'In posizione',
    'Mi ricevi?',
    'Richiedo supporto',
  ];

  @override
  void initState() {
    super.initState();
    _controller = context.read<RadioController>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_controller.openDirectChat(widget.peerId));
      }
    });
  }

  @override
  void dispose() {
    _controller.closeDirectChat(widget.peerId);
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send([String? quick]) async {
    final message = (quick ?? _text.text).trim();
    if (message.isEmpty) {
      return;
    }
    if (quick == null) {
      _text.clear();
    }
    final sent = await _controller.sendDirectMessage(widget.peerId, message);
    if (sent && mounted) {
      _focus.requestFocus();
    }
  }

  void _scheduleScroll(List<DirectChatMessage> messages) {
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
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final peer = controller.allMembers.firstWhereOrNull(
      (member) => member.deviceId == widget.peerId,
    );
    final messages = controller.directMessagesFor(widget.peerId);
    final callsign = peer?.callsign ?? 'OPERATORE';
    final canWrite = controller.isConnected;
    final incoming =
        controller.directIncoming &&
        controller.directTalkerPeerId == widget.peerId;
    final transmitting = controller.directTransmitting;
    final opening = controller.directPttPressed && !transmitting;
    final canTalk =
        canWrite && (peer?.online ?? false) && !controller.directIncoming;
    _scheduleScroll(messages);

    return Scaffold(
      backgroundColor: TacColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 6),
              child: Row(
                children: [
                  _CircleButton(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 10),
                  if (peer != null)
                    MemberAvatar(member: peer, size: 42)
                  else
                    const SizedBox(width: 42, height: 42),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          callsign,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TacType.display(size: 21),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          peer == null
                              ? 'OPERATORE NON DISPONIBILE'
                              : 'COLLEGAMENTO DIRETTO · '
                                    '${peer.online ? 'IN LINEA' : 'OFFLINE'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TacType.mono(
                            size: 7.5,
                            weight: FontWeight.w700,
                            color: peer?.online == true
                                ? TacColors.primary
                                : TacColors.dim,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (peer != null) StatusPill(status: peer.status),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: TacColors.surface2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: TacColors.line),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_open_rounded,
                      size: 14,
                      color: TacColors.amber,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Chat e voce solo con $callsign · non cifrate',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TacType.mono(size: 7, color: TacColors.muted),
                      ),
                    ),
                    if (controller.directUnreadFor(widget.peerId) == 0)
                      Text(
                        '1:1',
                        style: TacType.mono(
                          size: 8,
                          weight: FontWeight.w700,
                          color: TacColors.action,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: messages.isEmpty
                  ? _EmptyDirect(callsign: callsign)
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final message = messages[index];
                        final previous = index == 0
                            ? null
                            : messages[index - 1];
                        final showMeta =
                            previous == null ||
                            previous.fromDeviceId != message.fromDeviceId ||
                            message.sentAt
                                    .difference(previous.sentAt)
                                    .inMinutes >
                                3;
                        return _DirectBubble(
                          message: message,
                          showMeta: showMeta,
                        );
                      },
                    ),
            ),
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _replies.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final reply = _replies[index];
                  return GestureDetector(
                    onTap: canWrite ? () => _send(reply) : null,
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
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
                        enabled: canWrite,
                        minLines: 1,
                        maxLines: 3,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        style: TacType.body(size: 13.5),
                        decoration: InputDecoration(
                          hintText: canWrite
                              ? 'Messaggio diretto a $callsign…'
                              : 'Relay non connesso',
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
                      onTap: canWrite ? () => _send() : null,
                      child: Container(
                        width: 36,
                        height: 36,
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: canWrite
                              ? TacColors.action
                              : TacColors.surfaceContainerHighest,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.send_rounded,
                          size: 16,
                          color: canWrite ? Colors.white : TacColors.dim,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: _DirectPttBar(
                enabled: canTalk,
                transmitting: transmitting,
                opening: opening,
                incoming: incoming,
                incomingCallsign: controller.directTalkerCallsign,
                callsign: callsign,
                onStart: () {
                  HapticFeedback.mediumImpact();
                  unawaited(controller.beginDirectPtt(widget.peerId));
                },
                onEnd: () => unawaited(controller.endDirectPtt()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DirectPttBar extends StatelessWidget {
  const _DirectPttBar({
    required this.enabled,
    required this.transmitting,
    required this.opening,
    required this.incoming,
    required this.incomingCallsign,
    required this.callsign,
    required this.onStart,
    required this.onEnd,
  });

  final bool enabled;
  final bool transmitting;
  final bool opening;
  final bool incoming;
  final String? incomingCallsign;
  final String callsign;
  final VoidCallback onStart;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final active = transmitting || opening;
    final background = incoming
        ? TacColors.primary
        : active
        ? TacColors.red
        : TacColors.action;
    final label = incoming
        ? 'IN RICEZIONE · ${(incomingCallsign ?? callsign).toUpperCase()}'
        : transmitting
        ? 'IN TRASMISSIONE · RILASCIA'
        : opening
        ? 'APERTURA MICROFONO…'
        : enabled
        ? 'TIENI PREMUTO PER PARLARE'
        : 'OPERATORE NON DISPONIBILE';
    return Semantics(
      button: true,
      enabled: enabled && !incoming,
      label: 'Parla in diretta con $callsign',
      child: Listener(
        onPointerDown: enabled
            ? (_) {
                HapticFeedback.mediumImpact();
                onStart();
              }
            : null,
        onPointerUp: enabled ? (_) => onEnd() : null,
        onPointerCancel: enabled ? (_) => onEnd() : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 56,
          decoration: BoxDecoration(
            color: background.withValues(alpha: enabled || active ? 1 : 0.45),
            borderRadius: BorderRadius.circular(18),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: background.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                incoming
                    ? Icons.volume_up_rounded
                    : active
                    ? Icons.wifi_tethering_rounded
                    : Icons.mic_none_rounded,
                size: 20,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TacType.mono(
                    size: 9,
                    weight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DirectBubble extends StatelessWidget {
  const _DirectBubble({required this.message, required this.showMeta});

  final DirectChatMessage message;
  final bool showMeta;

  @override
  Widget build(BuildContext context) {
    final mine = message.isMine;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.8,
        ),
        margin: EdgeInsets.only(
          top: showMeta ? 9 : 2,
          left: mine ? 46 : 0,
          right: mine ? 0 : 46,
        ),
        child: Column(
          crossAxisAlignment: mine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (showMeta)
              Padding(
                padding: const EdgeInsets.only(bottom: 3, left: 2, right: 2),
                child: Text(
                  mine
                      ? 'TU · ${formatClock(message.sentAt)}'
                      : '${message.fromCallsign} · ${formatClock(message.sentAt)}',
                  style: TacType.mono(
                    size: 6.5,
                    weight: FontWeight.w700,
                    color: TacColors.dim,
                  ),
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
              child: Text(
                message.decryptFailed
                    ? 'Messaggio non leggibile'
                    : message.text,
                style: TacType.body(
                  size: 12.5,
                  color: mine ? TacColors.onSecondaryContainer : TacColors.text,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyDirect extends StatelessWidget {
  const _EmptyDirect({required this.callsign});

  final String callsign;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: TacColors.secondaryContainer,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.forum_outlined,
                size: 28,
                color: TacColors.action,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Nessun messaggio diretto',
              textAlign: TextAlign.center,
              style: TacType.display(size: 19),
            ),
            const SizedBox(height: 5),
            Text(
              'Scrivi a $callsign o tieni premuto PARLA. '
              'Solo il suo dispositivo riceve messaggi e voce.',
              textAlign: TextAlign.center,
              style: TacType.body(
                size: 11.5,
                color: TacColors.muted,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap});

  final IconData icon;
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
        child: Icon(icon, size: 19, color: TacColors.text),
      ),
    );
  }
}
