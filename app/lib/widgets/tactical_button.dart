import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

enum TacticalButtonVariant { primary, outline, danger }

class TacticalButton extends StatelessWidget {
  const TacticalButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = TacticalButtonVariant.outline,
    this.expand = false,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final TacticalButtonVariant variant;
  final bool expand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final color = switch (variant) {
      TacticalButtonVariant.primary => TacColors.black,
      TacticalButtonVariant.danger => TacColors.red,
      TacticalButtonVariant.outline => TacColors.text,
    };
    final background = switch (variant) {
      TacticalButtonVariant.primary => TacColors.primary,
      TacticalButtonVariant.danger => TacColors.red.withValues(alpha: 0.10),
      TacticalButtonVariant.outline => Colors.transparent,
    };
    final border = switch (variant) {
      TacticalButtonVariant.primary => TacColors.primary,
      TacticalButtonVariant.danger => TacColors.red.withValues(alpha: 0.6),
      TacticalButtonVariant.outline => TacColors.lineHot,
    };
    final child = GestureDetector(
      onTap: enabled ? onPressed : null,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 9 : 13,
          ),
          decoration: BoxDecoration(
            color: background,
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: compact ? 15 : 17, color: color),
                const SizedBox(width: 8),
              ],
              Text(
                label.toUpperCase(),
                style: TacType.mono(
                  size: compact ? 9.5 : 11,
                  weight: FontWeight.w700,
                  color: color,
                  letterSpacing: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: child) : child;
  }
}
