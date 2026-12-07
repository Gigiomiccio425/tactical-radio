import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Pulsante PTT Material 3: cerchio pieno, stato TX in ambra, pressione
/// continua di default e tocco singolo quando il canale è aperto.
class PttButton extends StatelessWidget {
  const PttButton({
    super.key,
    required this.enabled,
    required this.transmitting,
    required this.pressed,
    required this.busy,
    required this.onPressStart,
    required this.onPressEnd,
    this.talker,
    this.priority = false,
    this.latched = false,
  });

  final bool enabled;
  final bool transmitting;
  final bool pressed;
  final bool busy;
  final VoidCallback onPressStart;
  final VoidCallback onPressEnd;
  final String? talker;
  final bool priority;

  /// Canale aperto: il PTT è a scatto, un tocco apre e un altro chiude la
  /// trasmissione invece di richiedere la pressione continua.
  final bool latched;

  void _toggle() {
    HapticFeedback.mediumImpact();
    if (transmitting || pressed) {
      onPressEnd();
    } else {
      onPressStart();
    }
  }

  String get _status {
    if (transmitting) {
      return latched
          ? 'TRASMISSIONE · TOCCA PER CHIUDERE'
          : 'TRASMISSIONE IN CORSO';
    }
    if (pressed) {
      return 'APERTURA CANALE…';
    }
    if (busy) {
      return 'RICEZIONE${talker != null ? ' · $talker' : ''} · PUOI PARLARE';
    }
    if (latched) {
      return 'MANI LIBERE · TOCCA PER PARLARE';
    }
    if (priority) {
      return 'PRIORITÀ COMANDANTE';
    }
    return 'TIENI PREMUTO PER PARLARE';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = transmitting
        ? scheme.secondary
        : busy
        ? scheme.secondary
        : latched
        ? scheme.primary
        : scheme.onSurfaceVariant;
    final status = _status;

    final button = SizedBox(
      width: 84,
      height: 84,
      child: FilledButton(
        onPressed: enabled ? (latched ? _toggle : () {}) : null,
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          shape: const CircleBorder(),
          minimumSize: const Size(84, 84),
          backgroundColor: transmitting
              ? scheme.secondary
              : scheme.secondaryContainer,
          foregroundColor: transmitting
              ? scheme.onSecondary
              : scheme.onSecondaryContainer,
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          disabledForegroundColor: scheme.outline,
          elevation: transmitting ? 6 : 2,
          shadowColor: Colors.black,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              transmitting
                  ? Icons.wifi_tethering_rounded
                  : Icons.mic_none_rounded,
              size: 26,
            ),
            const SizedBox(height: 4),
            Text(
              transmitting ? 'ON AIR' : 'PTT',
              style: TextStyle(
                fontFamily: 'Roboto',
                fontSize: transmitting ? 11 : 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
                color: transmitting
                    ? scheme.onSecondary
                    : scheme.onSecondaryContainer,
              ),
            ),
          ],
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (latched)
          button
        else
          Listener(
            onPointerDown: enabled
                ? (_) {
                    HapticFeedback.mediumImpact();
                    onPressStart();
                  }
                : null,
            onPointerUp: enabled ? (_) => onPressEnd() : null,
            onPointerCancel: enabled ? (_) => onPressEnd() : null,
            child: button,
          ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 140),
          child: Text(
            status,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Roboto',
              fontSize: 9,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.6,
              height: 1.3,
              color: accent,
            ),
          ),
        ),
      ],
    );
  }
}
