import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../models/sos_event.dart';
import '../state/radio_controller.dart';
import '../widgets/section_label.dart';
import '../widgets/tactical_background.dart';
import '../widgets/tactical_button.dart';
import '../widgets/tactical_card.dart';
import '../widgets/tac_header.dart';
import 'settings_screen.dart';

class SosScreen extends StatefulWidget {
  const SosScreen({super.key, this.onOpenMap});

  /// Porta alla scheda mappa con il marker SOS.
  final VoidCallback? onOpenMap;

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  final TextEditingController _reason = TextEditingController();
  Timer? _holdTimer;
  double _hold = 0;
  bool _triggering = false;
  bool _autoSms = true;

  static const _reasons = [
    ('FERITO', 'Operatore ferito'),
    ('SOTTO TIRO', 'Sotto tiro'),
    ('PERSO', 'Posizione persa'),
    ('MEDICO', 'Supporto medico'),
    ('EVACUARE', 'Evacuazione immediata'),
  ];

  @override
  void dispose() {
    _holdTimer?.cancel();
    _reason.dispose();
    super.dispose();
  }

  void _beginHold() {
    if (_triggering || context.read<RadioController>().activeSos != null) {
      return;
    }
    HapticFeedback.mediumImpact();
    _holdTimer?.cancel();
    setState(() => _hold = 0);
    _holdTimer = Timer.periodic(const Duration(milliseconds: 80), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _hold = (_hold + 0.04).clamp(0.0, 1.0));
      if (_hold >= 1) {
        timer.cancel();
        unawaited(_fire());
      }
    });
  }

  void _endHold() {
    _holdTimer?.cancel();
    if (!_triggering) {
      setState(() => _hold = 0);
    }
  }

  Future<void> _fire() async {
    if (_triggering) {
      return;
    }
    setState(() => _triggering = true);
    final controller = context.read<RadioController>();
    final event = await controller.triggerSos(message: _reason.text.trim());
    if (!mounted) {
      return;
    }
    setState(() {
      _triggering = false;
      _hold = 0;
    });
    if (event == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('SOS non inviato. Controlla la connessione.'),
        ),
      );
      return;
    }
    unawaited(HapticFeedback.heavyImpact());
    if (_autoSms && controller.settings.sosContactPhone.trim().isNotEmpty) {
      unawaited(controller.openSosSms(message: _reason.text.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final event = controller.activeSos;
    return TacticalScaffold(
      resizeToAvoidBottomInset: true,
      child: Column(
        children: [
          TacHeader(
            title: 'SOS',
            subtitle: 'PROTOCOLLO DI EMERGENZA',
            showBack: true,
            actions: [
              if (widget.onOpenMap != null)
                IconButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onOpenMap!();
                  },
                  icon: const Icon(Icons.map_outlined, size: 19),
                  color: TacColors.primary,
                  tooltip: 'Apri mappa',
                ),
              IconButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SettingsScreen(),
                  ),
                ),
                icon: const Icon(Icons.settings_outlined, size: 19),
                color: TacColors.muted,
              ),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (event != null)
                    _ActiveSosCard(
                      event: event,
                      controller: controller,
                      onOpenMap: widget.onOpenMap,
                    )
                  else ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: TacColors.red.withValues(alpha: 0.07),
                        border: Border.all(
                          color: TacColors.red.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 20,
                            color: TacColors.red,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              'Questa azione attiva la sirena su tutti i dispositivi e condivide la posizione con il team. Usala solo in emergenza.',
                              style: TacType.body(
                                size: 11.5,
                                color: TacColors.muted,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const SectionLabel('Motivo · opzionale'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _reasons.map((reason) {
                        final selected = _reason.text == reason.$2;
                        return GestureDetector(
                          onTap: () => setState(() => _reason.text = reason.$2),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? TacColors.red.withValues(alpha: 0.10)
                                  : TacColors.surface2,
                              border: Border.all(
                                color: selected
                                    ? TacColors.red.withValues(alpha: 0.6)
                                    : TacColors.line,
                              ),
                            ),
                            child: Text(
                              reason.$1,
                              style: TacType.mono(
                                size: 8,
                                weight: FontWeight.w700,
                                color: selected
                                    ? TacColors.red
                                    : TacColors.muted,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _reason,
                      maxLength: 240,
                      maxLines: 2,
                      style: TacType.body(size: 13),
                      decoration: const InputDecoration(
                        hintText: 'Dettagli per la squadra (opzionale)',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TacticalCard(
                      padding: const EdgeInsets.all(12),
                      accent: controller.ownLocation == null
                          ? TacColors.amber
                          : TacColors.primaryDim,
                      child: Row(
                        children: [
                          Icon(
                            controller.ownLocation == null
                                ? Icons.location_searching_rounded
                                : Icons.location_on_outlined,
                            size: 20,
                            color: controller.ownLocation == null
                                ? TacColors.amber
                                : TacColors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'POSIZIONE SOS',
                                  style: TacType.label(size: 7.5),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  controller.ownLocation == null
                                      ? 'In acquisizione…'
                                      : '${controller.ownLocation!.latitude.toStringAsFixed(5)}, ${controller.ownLocation!.longitude.toStringAsFixed(5)}',
                                  style: TacType.mono(
                                    size: 10,
                                    color: TacColors.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TacticalButton(
                            label: 'Aggiorna',
                            compact: true,
                            onPressed: () =>
                                controller.sendLocationNow(shareInChat: false),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    TacticalCard(
                      padding: const EdgeInsets.all(12),
                      accent: TacColors.amber,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.sms_outlined,
                            size: 18,
                            color: TacColors.amber,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'SMS AL CONTATTO',
                                  style: TacType.label(size: 7.5),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  controller.settings.sosContactPhone.isEmpty
                                      ? 'Nessun contatto configurato'
                                      : '${controller.settings.sosContactName} · ${controller.settings.sosContactPhone}',
                                  style: TacType.mono(
                                    size: 9,
                                    color:
                                        controller
                                            .settings
                                            .sosContactPhone
                                            .isEmpty
                                        ? TacColors.amber
                                        : TacColors.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TacticalButton(
                            label: 'Configura',
                            compact: true,
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SettingsScreen(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const SizedBox(width: 2),
                        Text(
                          'APRI SMS AL CONTATTO DOPO L\'INVIO',
                          style: TacType.label(size: 7.5),
                        ),
                        const Spacer(),
                        Switch(
                          value: _autoSms,
                          onChanged: (value) =>
                              setState(() => _autoSms = value),
                          activeThumbColor: TacColors.primary,
                          activeTrackColor: TacColors.primary.withValues(
                            alpha: 0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: _HoldButton(
                        progress: _hold,
                        busy: _triggering,
                        onHoldStart: _beginHold,
                        onHoldEnd: _endHold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: Text(
                        'Il relay inoltra il SOS anche in modalità REST se il WebSocket è caduto. La sirena locale può essere silenziata, l\'allarme resta attivo.',
                        textAlign: TextAlign.center,
                        style: TacType.body(
                          size: 10.5,
                          color: TacColors.dim,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HoldButton extends StatelessWidget {
  const _HoldButton({
    required this.progress,
    required this.busy,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  final double progress;
  final bool busy;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  @override
  Widget build(BuildContext context) {
    final holding = progress > 0;
    return Semantics(
      button: true,
      label: 'Tieni premuto per inviare SOS',
      child: GestureDetector(
        onLongPressStart: (_) => onHoldStart(),
        onLongPressEnd: (_) => onHoldEnd(),
        onLongPressCancel: onHoldEnd,
        child: SizedBox(
          width: 230,
          height: 230,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: const Size(230, 230),
                painter: _HoldPainter(progress: progress),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 184,
                height: 184,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: holding
                        ? [const Color(0xFF6E1515), const Color(0xFF250505)]
                        : [const Color(0xFF3A0B0B), const Color(0xFF160303)],
                  ),
                  border: Border.all(
                    color: TacColors.red.withValues(alpha: holding ? 1 : 0.65),
                    width: 1.6,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: TacColors.red.withValues(
                        alpha: holding ? 0.35 : 0.14,
                      ),
                      blurRadius: holding ? 34 : 20,
                      spreadRadius: holding ? 8 : 2,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.sos_rounded,
                      size: 56,
                      color: TacColors.red.withValues(alpha: busy ? 0.5 : 1),
                    ),
                    Text(
                      busy ? 'INVIO…' : 'SOS',
                      style: TacType.display(
                        size: 38,
                        letterSpacing: 3,
                        color: TacColors.red,
                      ),
                    ),
                    Text(
                      holding
                          ? 'RILASCIA PER ANNULLARE'
                          : 'TIENI PREMUTO 2 SEC',
                      textAlign: TextAlign.center,
                      style: TacType.mono(
                        size: 7.5,
                        weight: FontWeight.w700,
                        color: TacColors.red.withValues(alpha: 0.8),
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoldPainter extends CustomPainter {
  const _HoldPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: 104);
    final background = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = TacColors.red.withValues(alpha: 0.18);
    canvas.drawCircle(center, 104, background);
    if (progress <= 0) {
      return;
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..color = TacColors.red;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, paint);
  }

  @override
  bool shouldRepaint(covariant _HoldPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class _ActiveSosCard extends StatelessWidget {
  const _ActiveSosCard({
    required this.event,
    required this.controller,
    this.onOpenMap,
  });

  final SosEvent event;
  final RadioController controller;
  final VoidCallback? onOpenMap;

  List<String> _ackCallsigns() {
    final names = <String>[];
    for (final id in event.acknowledgedBy) {
      var label = id;
      for (final member in controller.allMembers) {
        if (member.deviceId == id) {
          label = member.callsign;
          break;
        }
      }
      names.add(label);
    }
    return names;
  }

  @override
  Widget build(BuildContext context) {
    final mine = event.deviceId == controller.myId;
    final acknowledged =
        controller.myId != null &&
        event.acknowledgedBy.contains(controller.myId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: TacColors.red.withValues(alpha: 0.09),
            border: Border.all(color: TacColors.red.withValues(alpha: 0.7)),
            boxShadow: [
              BoxShadow(
                color: TacColors.red.withValues(alpha: 0.12),
                blurRadius: 26,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.sos_rounded, color: TacColors.red, size: 28),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SOS ATTIVO',
                          style: TacType.display(
                            size: 26,
                            letterSpacing: 2,
                            color: TacColors.red,
                          ),
                        ),
                        Text(
                          '${event.callsign} · ${formatClock(event.createdAt)}',
                          style: TacType.mono(size: 9, color: TacColors.muted),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    mine ? 'TUO' : 'RICEVUTO',
                    style: TacType.label(size: 7.5, color: TacColors.red),
                  ),
                ],
              ),
              if (event.message != null && event.message!.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  event.message!,
                  style: TacType.body(
                    size: 14,
                    color: TacColors.text,
                    height: 1.45,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _SosInfo(
                label: 'POSIZIONE',
                value: event.point == null
                    ? 'Non disponibile'
                    : '${event.point!.latitude.toStringAsFixed(5)}, ${event.point!.longitude.toStringAsFixed(5)}',
              ),
              const SizedBox(height: 7),
              _SosInfo(
                label: 'ACKNOWLEDGE',
                value: '${event.acknowledgedBy.length} operatori',
              ),
              if (event.acknowledgedBy.isNotEmpty) ...[
                const SizedBox(height: 6),
                _SosInfo(
                  label: 'IN ASCOLTO',
                  value: _ackCallsigns().join(' · '),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  if (!mine && !acknowledged)
                    TacticalButton(
                      label: 'Acknowledge',
                      icon: Icons.check_rounded,
                      variant: TacticalButtonVariant.primary,
                      compact: true,
                      onPressed: controller.acknowledgeSos,
                    ),
                  if (onOpenMap != null)
                    TacticalButton(
                      label: 'Mappa',
                      icon: Icons.map_outlined,
                      compact: true,
                      onPressed: () {
                        Navigator.of(context).pop();
                        onOpenMap!();
                      },
                    ),
                  if (event.point != null)
                    TacticalButton(
                      label: 'Raggiungi',
                      icon: Icons.navigation_rounded,
                      compact: true,
                      onPressed: () => controller.openMapsFor(event.point),
                    ),
                  TacticalButton(
                    label: 'Sms',
                    icon: Icons.sms_outlined,
                    compact: true,
                    onPressed: () => controller.openSosSms(),
                  ),
                  if (!controller.sirenMuted)
                    TacticalButton(
                      label: 'Silenzia sirena',
                      icon: Icons.volume_off_outlined,
                      compact: true,
                      onPressed: controller.silenceSiren,
                    ),
                  if (mine || controller.isCommander)
                    TacticalButton(
                      label: 'Chiudi allarme',
                      icon: Icons.close_rounded,
                      variant: TacticalButtonVariant.danger,
                      compact: true,
                      onPressed: controller.resolveSos,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'L\'allarme resta attivo finché non viene chiuso dal creatore o da un comandante. La sirena è attiva su tutti i dispositivi che ricevono il segnale.',
          style: TacType.body(size: 11.5, color: TacColors.muted, height: 1.5),
        ),
      ],
    );
  }
}

class _SosInfo extends StatelessWidget {
  const _SosInfo({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: TacType.label(size: 7.5)),
        ),
        Expanded(
          child: Text(
            value,
            style: TacType.mono(size: 9.5, color: TacColors.text),
          ),
        ),
      ],
    );
  }
}
