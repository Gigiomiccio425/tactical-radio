import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/channel_colors.dart';
import '../core/theme.dart';
import '../models/scanned_payload.dart';
import '../models/tactical_channel.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_key_sheet.dart';
import '../widgets/empty_state.dart';
import 'qr_scanner_screen.dart';
import '../widgets/section_label.dart';
import '../widgets/tactical_button.dart';
import '../widgets/tactical_card.dart';
import '../widgets/tac_header.dart';

class ChannelsScreen extends StatelessWidget {
  const ChannelsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final channels = controller.channels;
    return Column(
      children: [
        TacHeader(
          title: 'Canali',
          subtitle:
              '${channels.length} reti · ${controller.members.length} operatori',
          actions: [
            IconButton(
              onPressed: () => _importKey(context, controller),
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
              color: TacColors.muted,
              tooltip: 'Importa chiave canale',
            ),
            IconButton(
              onPressed: () => _createChannel(context, controller),
              icon: const Icon(Icons.add_rounded, size: 22),
              color: TacColors.primary,
              tooltip: 'Nuovo canale',
            ),
          ],
        ),
        Expanded(
          child: channels.isEmpty
              ? EmptyState(
                  icon: Icons.graphic_eq_rounded,
                  title: 'Nessun canale',
                  message: 'Crea una rete tattica e condividi la chiave con la squadra.',
                  action: TacticalButton(
                    label: 'Crea canale',
                    icon: Icons.add_rounded,
                    variant: TacticalButtonVariant.primary,
                    onPressed: () => _createChannel(context, controller),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 96),
                  children: [
                    TacticalCard(
                      padding: const EdgeInsets.all(14),
                      accent: TacColors.primaryDim,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.lock_open_rounded,
                            color: TacColors.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'CANALI APERTI DI SQUADRA',
                                  style: TacType.mono(
                                    size: 9,
                                    weight: FontWeight.w700,
                                    color: TacColors.text,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Chi è connesso al relay può parlare e scrivere senza chiave. La cifratura AES resta opzionale per i canali riservati.',
                                  style: TacType.body(
                                    size: 11.5,
                                    color: TacColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TacticalButton(
                      label: 'Importa chiave da QR',
                      icon: Icons.qr_code_scanner_rounded,
                      expand: true,
                      onPressed: () => _importKey(context, controller),
                    ),
                    const SizedBox(height: 18),
                    const SectionLabel('Reti disponibili'),
                    const SizedBox(height: 8),
                    ...List.generate(channels.length, (index) {
                      final channel = channels[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _ChannelRow(
                          channel: channel,
                          index: index,
                          color: controller.channelColor(channel.id),
                          active: channel.id == controller.activeChannelId,
                          hasKey: controller.hasChannelKey(channel.id),
                          memberCount: controller.members
                              .where(
                                (member) =>
                                    member.channels.contains(channel.id),
                              )
                              .length,
                          unread: controller.unreadFor(channel.id),
                          onTap: () => controller.selectChannel(channel.id),
                          onKey: () => showChannelKeySheet(
                            context,
                            controller,
                            channelId: channel.id,
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 10),
                    Text(
                      'I canali aperti passano dal relay senza cifratura: chiunque sia connesso può ascoltare e parlare. Attiva una chiave solo per i canali riservati.',
                      style: TacType.body(
                        size: 10.5,
                        color: TacColors.dim,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _createChannel(
    BuildContext context,
    RadioController controller,
  ) async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _CreateChannelDialog(controller: controller),
    );
    if (created == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Canale aperto creato: chi è connesso può parlare.'),
        ),
      );
    }
  }

  Future<void> _importKey(
    BuildContext context,
    RadioController controller,
  ) async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScannerScreen(title: 'QR CHIAVE'),
      ),
    );
    if (raw == null || !context.mounted) {
      return;
    }
    try {
      final payload = ScannedPayload.parse(raw);
      final invite = payload.channel;
      if (invite == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Questo QR non è una chiave canale.')),
        );
        return;
      }
      await controller.importChannelInvite(invite);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Chiave importata per ${invite.name}.')),
        );
      }
    } on FormatException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow({
    required this.channel,
    required this.index,
    required this.color,
    required this.active,
    required this.hasKey,
    required this.memberCount,
    required this.unread,
    required this.onTap,
    required this.onKey,
  });

  final TacticalChannel channel;
  final int index;
  final Color color;
  final bool active;
  final bool hasKey;
  final int memberCount;
  final int unread;
  final VoidCallback onTap;
  final VoidCallback onKey;

  @override
  Widget build(BuildContext context) {
    return TacticalCard(
      padding: EdgeInsets.zero,
      onTap: onTap,
      accent: active ? color : color.withValues(alpha: 0.45),
      borderColor: active ? color.withValues(alpha: 0.7) : TacColors.line,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: active ? 0.14 : 0.05),
                border: Border.all(
                  color: color.withValues(alpha: active ? 0.8 : 0.35),
                ),
              ),
              child: Center(
                child: Text(
                  (index + 1).toString().padLeft(2, '0'),
                  style: TacType.mono(
                    size: 12,
                    weight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          channel.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TacType.display(size: 20, letterSpacing: 1.2),
                        ),
                      ),
                      if (active) ...[
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          color: color,
                          child: Text(
                            'ATTIVO',
                            style: TacType.mono(
                              size: 6.5,
                              weight: FontWeight.w700,
                              color: TacColors.black,
                            ),
                          ),
                        ),
                      ],
                      if (unread > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          color: TacColors.amber,
                          child: Text(
                            '$unread',
                            style: TacType.mono(
                              size: 7,
                              weight: FontWeight.w700,
                              color: TacColors.black,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        channel.frequency,
                        style: TacType.mono(size: 9, color: TacColors.amber),
                      ),
                      const SizedBox(width: 8),
                      Container(width: 6, height: 6, color: color),
                      const SizedBox(width: 3),
                      Text(
                        ChannelPalette.nameAt(index),
                        style: TacType.mono(
                          size: 7,
                          weight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Icon(
                        Icons.people_outline_rounded,
                        size: 11,
                        color: TacColors.dim,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '$memberCount',
                        style: TacType.mono(size: 8.5, color: TacColors.muted),
                      ),
                      const SizedBox(width: 9),
                      Icon(
                        hasKey
                            ? Icons.lock_outline_rounded
                            : Icons.lock_open_rounded,
                        size: 11,
                        color: hasKey ? TacColors.primary : TacColors.muted,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        hasKey ? 'E2EE' : 'APERTO',
                        style: TacType.mono(
                          size: 7.5,
                          weight: FontWeight.w700,
                          color: hasKey ? TacColors.primary : TacColors.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onKey,
              icon: Icon(
                hasKey ? Icons.qr_code_2_rounded : Icons.key_rounded,
                size: 20,
              ),
              color: hasKey ? TacColors.primary : TacColors.amber,
              tooltip: hasKey ? 'Condividi chiave' : 'Configura chiave',
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateChannelDialog extends StatefulWidget {
  const _CreateChannelDialog({required this.controller});

  final RadioController controller;

  @override
  State<_CreateChannelDialog> createState() => _CreateChannelDialogState();
}

class _CreateChannelDialogState extends State<_CreateChannelDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _frequency = TextEditingController(
    text: '446.031',
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _frequency.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    final frequency = _frequency.text.trim();
    if (name.length < 2) {
      setState(() => _error = 'Il nome deve avere almeno 2 caratteri.');
      return;
    }
    if (frequency.length < 3) {
      setState(() => _error = 'Inserisci una frequenza valida.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final channel = await widget.controller.createChannel(
      name: name,
      frequency: frequency,
    );
    if (!mounted) {
      return;
    }
    if (channel == null) {
      setState(() {
        _busy = false;
        _error = widget.controller.notice ?? 'Creazione non riuscita.';
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuovo canale'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Canale aperto: chi è connesso al relay può subito parlare. Potrai aggiungere una chiave AES in seguito.',
            style: TacType.body(size: 12, color: TacColors.muted),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.characters,
            autofocus: true,
            style: TacType.mono(size: 13),
            decoration: const InputDecoration(
              labelText: 'NOME CANALE',
              hintText: 'ES. ALPHA',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _frequency,
            keyboardType: TextInputType.text,
            style: TacType.mono(size: 13),
            decoration: const InputDecoration(
              labelText: 'FREQUENZA',
              hintText: '446.031',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TacType.body(size: 11.5, color: TacColors.red),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annulla'),
        ),
        TextButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Creazione…' : 'Crea'),
        ),
      ],
    );
  }
}
