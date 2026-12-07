import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/member.dart';

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status, this.compact = false});

  final TacticalStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.08),
        border: Border.all(color: status.color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(shape: BoxShape.circle, color: status.color),
          ),
          const SizedBox(width: 5),
          Text(
            status.code.toUpperCase(),
            style: TacType.mono(
              size: compact ? 7.5 : 8.5,
              weight: FontWeight.w700,
              color: status.color,
              letterSpacing: 0.7,
            ),
          ),
        ],
      ),
    );
  }
}
