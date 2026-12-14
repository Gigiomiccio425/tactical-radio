import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../models/scanned_payload.dart';
import '../state/radio_controller.dart';
import 'qr_scanner_screen.dart';
import '../widgets/section_label.dart';
import '../widgets/tactical_button.dart';
import '../widgets/tactical_card.dart';
import '../widgets/tactical_background.dart';

class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key});

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final TextEditingController _baseUrl = TextEditingController(
    text: 'https://umbrel.local:3000',
  );
  final TextEditingController _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _baseUrl.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    FocusScope.of(context).unfocus();
    final controller = context.read<RadioController>();
    final code = _code.text.trim().toUpperCase();
    if (code.length != 8) {
      setState(() => _error = 'Il codice di pairing è di 8 caratteri.');
      return;
    }
    if (_baseUrl.text.trim().isEmpty) {
      setState(() => _error = 'Inserisci l\'indirizzo del relay.');
      return;
    }
    setState(() => _error = null);
    final ok = await controller.pair(baseUrl: _baseUrl.text, code: code);
    if (!mounted) {
      return;
    }
    if (!ok) {
      setState(() => _error = controller.pairError ?? 'Pairing non riuscito.');
    }
  }

  Future<void> _scan() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const QrScannerScreen(title: 'QR PAIRING'),
      ),
    );
    if (raw == null || !mounted) {
      return;
    }
    try {
      final payload = ScannedPayload.parse(raw);
      final pairing = payload.pairing;
      if (pairing == null) {
        setState(
          () => _error = 'Questo QR contiene una chiave canale. Prima esegui il pairing con il relay, poi importa la chiave da Canali.',
        );
        return;
      }
      if (pairing.expiresAt != null &&
          pairing.expiresAt!.isBefore(DateTime.now())) {
        setState(
          () => _error = 'QR scaduto. Generane uno nuovo dalla console /console.',
        );
        return;
      }
      setState(() {
        _error = null;
        _baseUrl.text = pairing.baseUrl;
        _code.text = pairing.code;
      });
      await _pair();
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final error = _error ?? controller.pairError;
    return TacticalScaffold(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: TacColors.primary.withValues(alpha: 0.45),
                    ),
                    image: const DecorationImage(
                      image: AssetImage('assets/branding/app_icon.png'),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TACTICAL RADIO',
                      style: TacType.display(size: 20, letterSpacing: 2.4),
                    ),
                    Text(
                      'SECURE FIELD NETWORK',
                      style: TacType.label(size: 7.5, letterSpacing: 2.1),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: TacColors.line),
                  ),
                  child: Text(
                    'v1.3',
                    style: TacType.mono(size: 8, color: TacColors.dim),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 36),
            Text('COLLEGA', style: TacType.display(size: 46, letterSpacing: 3)),
            Text(
              'IL TUO TEAM',
              style: TacType.display(
                size: 46,
                letterSpacing: 3,
                color: TacColors.primary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Un relay Umbrel privato, canali cifrati e una rete tattica sempre in ascolto. Esegui il pairing creato dal comando.',
              style: TacType.body(
                size: 13,
                color: TacColors.muted,
                height: 1.55,
              ),
            ),
            const SizedBox(height: 26),
            TacticalCard(
              padding: const EdgeInsets.all(18),
              accent: TacColors.primary,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionLabel('Pairing rapido'),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        color: TacColors.primary.withValues(alpha: 0.08),
                        child: const Icon(
                          Icons.qr_code_scanner_rounded,
                          color: TacColors.primary,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SCANSIONA IL QR',
                              style: TacType.mono(
                                size: 10.5,
                                weight: FontWeight.w700,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Console relay → /console → CONFIGURAZIONE',
                              style: TacType.body(
                                size: 11.5,
                                color: TacColors.dim,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TacticalButton(
                    label: 'Apri scanner',
                    icon: Icons.qr_code_scanner_rounded,
                    variant: TacticalButtonVariant.primary,
                    expand: true,
                    onPressed: controller.pairing ? null : _scan,
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(child: Divider(color: TacColors.line)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          'OPPURE MANUALE',
                          style: TacType.label(size: 7.5),
                        ),
                      ),
                      const Expanded(child: Divider(color: TacColors.line)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _baseUrl,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: TacType.mono(size: 12.5),
                    decoration: const InputDecoration(
                      labelText: 'INDIRIZZO RELAY · HTTPS',
                      hintText: 'https://100.x.x.x:3000',
                      prefixIcon: Icon(
                        Icons.dns_outlined,
                        size: 18,
                        color: TacColors.dim,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLength: 8,
                    style: TacType.mono(
                      size: 20,
                      weight: FontWeight.w700,
                      letterSpacing: 5,
                      color: TacColors.primary,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'CODICE PAIRING · 8 CARATTERI',
                      hintText: 'XXXXXXXX',
                      counterText: '',
                      prefixIcon: Icon(
                        Icons.password_rounded,
                        size: 18,
                        color: TacColors.dim,
                      ),
                    ),
                    onSubmitted: (_) => _pair(),
                  ),
                  const SizedBox(height: 14),
                  TacticalButton(
                    label: controller.pairing
                        ? 'Connessione…'
                        : 'Collega al relay',
                    icon: Icons.link_rounded,
                    expand: true,
                    onPressed: controller.pairing ? null : _pair,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: TacColors.red.withValues(alpha: 0.07),
                        border: Border.all(
                          color: TacColors.red.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        error,
                        style: TacType.body(size: 11.5, color: TacColors.red),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 22),
            const SectionLabel('Prima di iniziare'),
            const SizedBox(height: 12),
            const _Step(
              number: '01',
              title: 'Installa il relay',
              text: 'Aggiungi l\'app Tactical Radio Relay al tuo Umbrel e avvia il container.',
            ),
            const _Step(
              number: '02',
              title: 'Apri la console',
              text: 'Visita /console sul relay con il token amministratore e crea un pairing per il tuo nominativo.',
            ),
            const _Step(
              number: '03',
              title: 'Collega il dispositivo',
              text: 'Scansiona il QR oppure inserisci indirizzo e codice. La chiave di sessione resta nel portachiavi sicuro.',
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  size: 14,
                  color: TacColors.primaryDim,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Collegamento solo HTTPS/WSS. Audio e messaggi sono cifrati AES-256-GCM sul dispositivo: il relay non possiede le chiavi dei canali.',
                    style: TacType.body(
                      size: 10.5,
                      color: TacColors.dim,
                      height: 1.5,
                    ),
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

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.text});

  final String number;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              number,
              style: TacType.mono(
                size: 10,
                weight: FontWeight.w700,
                color: TacColors.primaryDim,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: TacType.mono(
                    size: 10,
                    weight: FontWeight.w700,
                    color: TacColors.text,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: TacType.body(
                    size: 11.5,
                    color: TacColors.dim,
                    height: 1.45,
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
