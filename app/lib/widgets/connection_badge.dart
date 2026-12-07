import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/relay_service.dart';

class ConnectionBadge extends StatelessWidget {
  const ConnectionBadge({
    super.key,
    required this.state,
    required this.authenticated,
    this.compact = false,
  });

  final RelayConnectionState state;
  final bool authenticated;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final connected = authenticated && state == RelayConnectionState.connected;
    final syncing = state == RelayConnectionState.connecting ||
        state == RelayConnectionState.reconnecting;
    final color = connected
        ? TacColors.primary
        : syncing
            ? TacColors.amber
            : TacColors.red;
    final label = connected
        ? 'LINK'
        : syncing
            ? 'SYNC'
            : 'OFF';
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: 0.45)),
        color: color.withValues(alpha: 0.06),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TacType.mono(
              size: 8.5,
              weight: FontWeight.w700,
              color: color,
              letterSpacing: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}
