import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/theme.dart';
import '../state/radio_controller.dart';
import 'tactical_button.dart';

Future<void> showChannelKeySheet(
  BuildContext context,
  RadioController controller, {
  String? channelId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: TacColors.surface,
    builder: (context) => _ChannelKeySheet(
      controller: controller,
      channelId: channelId ?? controller.activeChannelId,
    ),
  );
}

class _ChannelKeySheet extends StatefulWidget {
  const _ChannelKeySheet({required this.controller, required this.channelId});

  final RadioController controller;
  final String? channelId;

  @override
  State<_ChannelKeySheet> createState() => _ChannelKeySheetState();
}

class _ChannelKeySheetState extends State<_ChannelKeySheet> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final channelId = widget.channelId;
    final channel = widget.controller.channels
        .where((candidate) => candidate.id == channelId)
        .firstOrNull;
    final key = channelId == null
        ? null
        : widget.controller.channelKey(channelId);
    final payload = channelId == null
        ? null
        : widget.controller.buildChannelInvitePayload(channelId: channelId);

    return SafeArea(
      child: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.key_rounded,
                      color: TacColors.amber,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'CHIAVE CANALE',
                      style: TacType.display(size: 22, letterSpacing: 1.8),
                    ),
                    const Spacer(),
                    Text(
                      channel?.name ?? '—',
                      style: TacType.mono(size: 10, color: TacColors.amber),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  key == null
                      ? 'Canale aperto: chi è connesso al relay può già parlare e scrivere senza chiave. La cifratura AES è opzionale: genera una chiave solo se vuoi un canale privato.'
                      : 'Canale cifrato: distribuisci questa chiave solo ai membri fidati. Chi la possiede può decifrare audio e messaggi; il relay non la vede mai.',
                  style: TacType.body(size: 12.5, color: TacColors.muted),
                ),
                const SizedBox(height: 16),
                if (key == null)
                  TacticalButton(
                    label: _busy ? 'Generazione…' : 'Genera chiave',
                    icon: Icons.lock_outline_rounded,
                    variant: TacticalButtonVariant.primary,
                    expand: true,
                    onPressed: _busy || channelId == null
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            await widget.controller.generateChannelKey(
                              channelId,
                            );
                            if (mounted) {
                              setState(() => _busy = false);
                            }
                          },
                  )
                else ...[
                  if (payload != null)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        color: Colors.white,
                        child: QrImageView(
                          data: payload,
                          version: QrVersions.auto,
                          size: 218,
                          backgroundColor: Colors.white,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Colors.black,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  SelectableText(
                    key,
                    style: TacType.mono(
                      size: 9,
                      color: TacColors.muted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TacticalButton(
                          label: 'Copia',
                          icon: Icons.copy_rounded,
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: key));
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Chiave copiata.'),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TacticalButton(
                          label: 'Rigenera',
                          icon: Icons.autorenew_rounded,
                          variant: TacticalButtonVariant.danger,
                          onPressed: _busy
                              ? null
                              : () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: const Text(
                                        'Rigenerare la chiave?',
                                      ),
                                      content: const Text(
                                        'I membri che usano la chiave attuale non potranno più decifrare i nuovi messaggi finché non condividi la nuova chiave.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, false),
                                          child: const Text('Annulla'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context, true),
                                          child: const Text('Rigenera'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed != true || channelId == null) {
                                    return;
                                  }
                                  setState(() => _busy = true);
                                  await widget.controller.generateChannelKey(
                                    channelId,
                                  );
                                  if (mounted) {
                                    setState(() => _busy = false);
                                  }
                                },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'La chiave è salvata nel portachiavi sicuro del dispositivo. Per importarne una su un altro telefono scansiona il QR da Canali → Importa.',
                    style: TacType.body(
                      size: 11,
                      color: TacColors.dim,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TacticalButton(
                  label: 'Chiudi',
                  expand: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
