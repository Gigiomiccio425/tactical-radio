import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/radio_controller.dart';
import '../widgets/channel_key_sheet.dart';
import '../widgets/connection_badge.dart';
import '../widgets/section_label.dart';
import '../widgets/status_pill.dart';
import '../widgets/tactical_button.dart';
import '../widgets/tactical_card.dart';
import '../widgets/tac_header.dart';
import '../widgets/tactical_background.dart';
import 'notification_center_screen.dart';
import 'recordings_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _contactName = TextEditingController();
  final TextEditingController _contactPhone = TextEditingController();
  bool _loaded = false;
  bool _savingContact = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) {
      return;
    }
    _loaded = true;
    final settings = context.read<RadioController>().settings;
    _contactName.text = settings.sosContactName;
    _contactPhone.text = settings.sosContactPhone;
  }

  @override
  void dispose() {
    _contactName.dispose();
    _contactPhone.dispose();
    super.dispose();
  }

  Future<void> _saveContact() async {
    setState(() => _savingContact = true);
    await context.read<RadioController>().updateSosContact(
      name: _contactName.text,
      phone: _contactPhone.text,
    );
    if (!mounted) {
      return;
    }
    setState(() => _savingContact = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Contatto SOS salvato.')));
  }

  Future<void> _logout(RadioController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Disconnettere il dispositivo?'),
        content: const Text(
          'La sessione e le chiavi canale verranno rimosse da questo telefono. Potrai rientrare con un nuovo pairing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Disconnetti'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await controller.logout();
    if (mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final keyedChannels = controller.channels
        .where((channel) => controller.hasChannelKey(channel.id))
        .length;
    return TacticalScaffold(
      child: Column(
        children: [
          TacHeader(
            title: 'Impostazioni',
            subtitle: 'Sistema · sicurezza · collegamento',
            showBack: true,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
              children: [
                const SectionLabel('Operatore'),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.all(14),
                  accent: TacColors.primaryDim,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              controller.callsign,
                              style: TacType.display(
                                size: 28,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: controller.isCommander
                                    ? TacColors.amber.withValues(alpha: 0.5)
                                    : controller.isDispatcher
                                    ? TacColors.blue.withValues(alpha: 0.5)
                                    : TacColors.line,
                              ),
                            ),
                            child: Text(
                              controller.myRoleLabel,
                              style: TacType.mono(
                                size: 7.5,
                                weight: FontWeight.w700,
                                color: controller.isCommander
                                    ? TacColors.amber
                                    : controller.isDispatcher
                                    ? TacColors.blue
                                    : TacColors.muted,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          StatusPill(status: controller.myStatus),
                          const SizedBox(width: 8),
                          ConnectionBadge(
                            state: controller.relayState,
                            authenticated: controller.authenticated,
                            compact: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _InfoRow(
                        label: 'RELAY',
                        value: controller.session?.server.baseUrl ?? '—',
                      ),
                      const SizedBox(height: 5),
                      _InfoRow(
                        label: 'DEVICE ID',
                        value: controller.myId ?? '—',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TacticalButton(
                        label: 'Riconnetti',
                        icon: Icons.sync_rounded,
                        compact: true,
                        onPressed: controller.retryConnection,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TacticalButton(
                        label: 'Disconnetti',
                        icon: Icons.logout_rounded,
                        compact: true,
                        variant: TacticalButtonVariant.danger,
                        onPressed: () => _logout(controller),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const SectionLabel('Comunicazioni'),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                  accent: TacColors.lineHot,
                  child: Column(
                    children: [
                      _SettingSwitch(
                        title: 'Condivisione posizione',
                        subtitle: 'Invia il fix GPS alla squadra e alla mappa.',
                        value: controller.locationSharing,
                        onChanged: (value) =>
                            unawaited(controller.setLocationSharing(value)),
                      ),
                      const Divider(height: 1, color: TacColors.line),
                      _SettingSwitch(
                        title: 'Registrazione canale',
                        subtitle: 'Salva TX/RX in WAV nella memoria privata.',
                        value: controller.recordingEnabled,
                        onChanged: (value) =>
                            unawaited(controller.setRecordingEnabled(value)),
                      ),
                      const Divider(height: 1, color: TacColors.line),
                      _SettingSwitch(
                        title: 'Effetti audio radio',
                        subtitle: 'Sidetone PTT, roger beep e chirp in stile Motorola.',
                        value: controller.radioSfxEnabled,
                        onChanged: (value) =>
                            unawaited(controller.setRadioSfx(value)),
                      ),
                      const Divider(height: 1, color: TacColors.line),
                      _SettingSwitch(
                        title: 'Blocca ghiera canali',
                        subtitle: 'Impedisce cambi canale accidentali durante il turno.',
                        value: controller.channelLocked,
                        onChanged: (value) =>
                            unawaited(controller.setChannelLock(value)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.all(12),
                  accent: TacColors.lineHot,
                  child: Row(
                    children: [
                      Icon(
                        controller.pushRegistered
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_off_outlined,
                        size: 18,
                        color: controller.pushRegistered
                            ? TacColors.primary
                            : TacColors.amber,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              controller.pushRegistered
                                  ? 'PUSH REGISTRATE'
                                  : controller.firebaseReady
                                  ? 'PUSH NON REGISTRATE'
                                  : 'PUSH DISATTIVATE',
                              style: TacType.mono(
                                size: 8.5,
                                weight: FontWeight.w700,
                                color: controller.pushRegistered
                                    ? TacColors.primary
                                    : TacColors.amber,
                                letterSpacing: 0.7,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              controller.firebaseReady
                                  ? 'Notifiche di SOS e traffico quando l\'app è in background.'
                                  : 'Aggiungi google-services.json e GoogleService-Info.plist per attivare Firebase.',
                              style: TacType.body(
                                size: 10.5,
                                color: TacColors.dim,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TacticalCard(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const RecordingsScreen(),
                    ),
                  ),
                  padding: const EdgeInsets.all(12),
                  accent: TacColors.lineHot,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.graphic_eq_rounded,
                        size: 18,
                        color: TacColors.muted,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          'REGISTRAZIONI LOCALI',
                          style: TacType.mono(
                            size: 9,
                            weight: FontWeight.w700,
                            color: TacColors.text,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      Text(
                        '${controller.recordings.length}',
                        style: TacType.mono(size: 9, color: TacColors.amber),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: TacColors.dim,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Audio radio'),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                  accent: TacColors.primary,
                  child: Column(
                    children: [
                      _SettingSwitch(
                        title: 'Altoparlante muto',
                        subtitle: 'Silenzia RX e toni, il PTT resta operativo.',
                        value: controller.outputMuted,
                        onChanged: (value) =>
                            unawaited(controller.setOutputMuted(value)),
                      ),
                      const Divider(height: 1, color: TacColors.line),
                      _SliderRow(
                        label: 'VOLUME',
                        value: controller.volume,
                        valueLabel: '${(controller.volume * 100).round()}%',
                        onChanged: controller.setVolume,
                      ),
                      _SliderRow(
                        label: 'SQUELCH',
                        value: controller.squelch,
                        valueLabel:
                            '${(controller.squelch * 100).round()}%',
                        onChanged: controller.setSquelch,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: TacticalButton(
                              label: 'Apri squelch 6 s',
                              icon: Icons.hearing_rounded,
                              compact: true,
                              onPressed: controller.monitorSquelch,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 18, color: TacColors.line),
                      _SettingSwitch(
                        title: 'Roger beep',
                        subtitle: 'Tono di chiusura trasmissione.',
                        value: controller.rogerBeep,
                        onChanged: (value) =>
                            unawaited(controller.setRogerBeep(value)),
                      ),
                      const Divider(height: 1, color: TacColors.line),
                      _SettingSwitch(
                        title: 'Sidetone',
                        subtitle: 'Bip di apertura portante quando premi PTT.',
                        value: controller.sideTone,
                        onChanged: (value) =>
                            unawaited(controller.setSideTone(value)),
                      ),
                      const Divider(height: 1, color: TacColors.line),
                      _SettingSwitch(
                        title: 'PTT a pressione continua',
                        subtitle: 'Disattiva per il PTT a scatto (mani libere).',
                        value: controller.pttHold,
                        onChanged: (value) =>
                            unawaited(controller.setPttHold(value)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                  accent: TacColors.amber,
                  child: Column(
                    children: [
                      _SettingSwitch(
                        title: 'Notifiche di sistema',
                        subtitle:
                            'SOS e traffico anche con l\'app in background.',
                        value: controller.notificationsEnabled,
                        onChanged: (value) =>
                            unawaited(controller.setNotificationsEnabled(value)),
                      ),
                      const Divider(height: 1, color: TacColors.line),
                      _SettingSwitch(
                        title: 'Mappe offline',
                        subtitle:
                            'Usa solo le tessere già scaricate, senza rete.',
                        value: controller.offlineMaps,
                        onChanged: (value) =>
                            unawaited(controller.setOfflineMaps(value)),
                      ),
                      const Divider(height: 1, color: TacColors.line),
                      _NavRow(
                        icon: Icons.notifications_none_rounded,
                        label: 'CENTRO NOTIFICHE',
                        trailing: '${controller.unreadNotices} NEW',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const NotificationCenterScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Contatto SOS'),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.all(14),
                  accent: TacColors.amber,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Usato dal pulsante SMS one-tap per inviare posizione e motivo dell\'allarme.',
                        style: TacType.body(size: 11.5, color: TacColors.muted),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _contactName,
                        style: TacType.mono(size: 12.5),
                        decoration: const InputDecoration(
                          labelText: 'NOME CONTATTO',
                          hintText: 'Centrale operativa',
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _contactPhone,
                        keyboardType: TextInputType.phone,
                        style: TacType.mono(size: 12.5),
                        decoration: const InputDecoration(
                          labelText: 'NUMERO DI TELEFONO',
                          hintText: '+39 333 000 0000',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TacticalButton(
                        label: _savingContact
                            ? 'Salvataggio…'
                            : 'Salva contatto',
                        icon: Icons.save_outlined,
                        expand: true,
                        onPressed: _savingContact ? null : _saveContact,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Configurazione'),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.all(14),
                  accent: TacColors.lineHot,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _InfoRow(
                        label: 'CANALI',
                        value: 'Aperti · chi è connesso può parlare',
                      ),
                      const SizedBox(height: 6),
                      _InfoRow(
                        label: 'ROSTER',
                        value: '${controller.members.length} operatori online',
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'STILE MAPPA',
                        style: TacType.mono(
                          size: 8.5,
                          weight: FontWeight.w700,
                          color: TacColors.muted,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final entry in const {
                            'dark': 'DARK',
                            'satellite': 'SATELLITE',
                            'topo': 'TOPO',
                          }.entries)
                            GestureDetector(
                              onTap: () =>
                                  unawaited(controller.setMapStyle(entry.key)),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: controller.mapStyle == entry.key
                                      ? TacColors.primary.withValues(
                                          alpha: 0.12,
                                        )
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: controller.mapStyle == entry.key
                                        ? TacColors.primary
                                        : TacColors.line,
                                  ),
                                ),
                                child: Text(
                                  entry.value,
                                  style: TacType.mono(
                                    size: 8.5,
                                    weight: FontWeight.w700,
                                    color: controller.mapStyle == entry.key
                                        ? TacColors.primary
                                        : TacColors.muted,
                                    letterSpacing: 0.7,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Sicurezza'),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.all(14),
                  accent: TacColors.primary,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.lock_open_rounded,
                            size: 18,
                            color: TacColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'CIFRATURA OPZIONALE',
                            style: TacType.mono(
                              size: 9,
                              weight: FontWeight.w700,
                              color: TacColors.primary,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        'I canali sono aperti: chi è connesso parla senza chiave. Se generi una chiave, audio e messaggi di quel canale passano a AES-256-GCM e il relay vede solo envelope cifrati.',
                        style: TacType.body(
                          size: 11.5,
                          color: TacColors.muted,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$keyedChannels/${controller.channels.length} canali con chiave su questo dispositivo',
                        style: TacType.mono(size: 8.5, color: TacColors.dim),
                      ),
                      const SizedBox(height: 10),
                      TacticalButton(
                        label: 'Chiave canale attivo',
                        icon: Icons.key_rounded,
                        compact: true,
                        onPressed: () =>
                            showChannelKeySheet(context, controller),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                const SectionLabel('Informazioni'),
                const SizedBox(height: 8),
                TacticalCard(
                  padding: const EdgeInsets.all(14),
                  accent: TacColors.line,
                  child: Column(
                    children: [
                      _InfoRow(
                        label: 'APP',
                        value: 'Tactical Radio 1.7.0 (build 12)',
                      ),
                      const SizedBox(height: 6),
                      _InfoRow(
                        label: 'RELAY',
                        value: controller.session == null
                            ? '—'
                            : '${controller.session!.server.name} ${controller.session!.server.version}',
                      ),
                      const SizedBox(height: 6),
                      const _InfoRow(
                        label: 'PIATTAFORMA',
                        value: 'Flutter · Android / iOS',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    'TACTICAL RADIO · SELF-HOSTED FIELD NETWORK',
                    style: TacType.mono(
                      size: 7.5,
                      color: TacColors.dim,
                      letterSpacing: 1.1,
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
}

class _SettingSwitch extends StatelessWidget {
  const _SettingSwitch({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: TacType.mono(
                    size: 9.5,
                    weight: FontWeight.w700,
                    color: TacColors.text,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TacType.body(
                    size: 10.5,
                    color: TacColors.dim,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: TacColors.primary,
          activeTrackColor: TacColors.primary.withValues(alpha: 0.3),
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.valueLabel,
    required this.onChanged,
  });

  final String label;
  final double value;
  final String valueLabel;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 66,
          child: Text(label, style: TacType.label(size: 7.5)),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 2,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: TacColors.primary,
              inactiveTrackColor: TacColors.line,
              thumbColor: TacColors.primary,
            ),
            child: Slider(value: value, onChanged: onChanged),
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            valueLabel,
            textAlign: TextAlign.right,
            style: TacType.mono(size: 7.5, color: TacColors.muted),
          ),
        ),
      ],
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.icon,
    required this.label,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 17, color: TacColors.muted),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                style: TacType.mono(
                  size: 9.5,
                  weight: FontWeight.w700,
                  color: TacColors.text,
                  letterSpacing: 0.6,
                ),
              ),
            ),
            Text(
              trailing,
              style: TacType.mono(size: 8, color: TacColors.amber),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              size: 17,
              color: TacColors.dim,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 76,
          child: Text(label, style: TacType.label(size: 7.5)),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: TacType.mono(size: 9.5, color: TacColors.text, height: 1.4),
          ),
        ),
      ],
    );
  }
}
