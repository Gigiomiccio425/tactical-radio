import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/channel_colors.dart';
import '../core/theme.dart';
import '../models/scanned_payload.dart';
import '../models/tactical_channel.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_key_sheet.dart';
import '../widgets/empty_state.dart';
import 'qr_scanner_screen.dart';

class ChannelsScreen extends StatelessWidget {
  const ChannelsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final channels = controller.channels;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          color: scheme.surfaceContainerHigh,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.lock_open_rounded,
                    color: scheme.onPrimaryContainer,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Canali aperti di squadra',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Chi è connesso al relay può parlare e scrivere senza chiave. La cifratura AES resta opzionale per i canali riservati.',
                        style: textTheme.bodySmall?.copyWith(height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _createChannel(context, controller),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Nuovo canale'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Importa chiave da QR',
              onPressed: () => _importKey(context, controller),
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 21),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text('Reti disponibili', style: textTheme.titleMedium),
            ),
            Text(
              '${channels.length}',
              style: textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (channels.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: EmptyState(
                icon: Icons.graphic_eq_rounded,
                title: 'Nessun canale',
                message: 'Crea una rete tattica e condividi la chiave con la squadra.',
                action: FilledButton.tonalIcon(
                  onPressed: () => _createChannel(context, controller),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Crea canale'),
                ),
              ),
            ),
          )
        else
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
                    .where((member) => member.channels.contains(channel.id))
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
          style: textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: active ? color.withValues(alpha: 0.08) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: active
              ? color.withValues(alpha: 0.75)
              : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: active ? 0.18 : 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              (index + 1).toString().padLeft(2, '0'),
              style: TacType.mono(
                size: 13,
                weight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                channel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (active) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'ATTIVO',
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: color,
                  ),
                ),
              ),
            ],
            if (unread > 0) ...[
              const SizedBox(width: 6),
              Badge.count(
                count: unread,
                child: Icon(
                  Icons.mark_chat_unread_outlined,
                  size: 16,
                  color: scheme.secondary,
                ),
              ),
            ],
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            children: [
              Text(
                channel.frequency,
                style: TacType.mono(size: 10, color: scheme.secondary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${ChannelPalette.nameAt(index)} · $memberCount · ${hasKey ? 'E2EE' : 'APERTO'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        trailing: IconButton(
          onPressed: onKey,
          icon: Icon(
            hasKey ? Icons.qr_code_2_rounded : Icons.key_rounded,
            size: 20,
          ),
          color: hasKey ? scheme.primary : scheme.secondary,
          tooltip: hasKey ? 'Condividi chiave' : 'Configura chiave',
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
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Nuovo canale'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Canale aperto: chi è connesso al relay può subito parlare. Potrai aggiungere una chiave AES in seguito.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.characters,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nome canale',
                hintText: 'Es. ALPHA',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _frequency,
              keyboardType: TextInputType.text,
              decoration: const InputDecoration(
                labelText: 'Frequenza',
                hintText: '446.031',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annulla'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Creazione…' : 'Crea'),
        ),
      ],
    );
  }
}
