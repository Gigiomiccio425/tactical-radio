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
      TacticalButtonVariant.primary => TacColors.onAction,
      TacticalButtonVariant.danger => TacColors.red,
      TacticalButtonVariant.outline => TacColors.text,
    };
    final background = switch (variant) {
      TacticalButtonVariant.primary => TacColors.action,
      TacticalButtonVariant.danger => TacColors.errorContainer,
      TacticalButtonVariant.outline => TacColors.surface,
    };
    final border = switch (variant) {
      TacticalButtonVariant.primary => TacColors.action,
      TacticalButtonVariant.danger => TacColors.red.withValues(alpha: 0.25),
      TacticalButtonVariant.outline => TacColors.line,
    };
    final child = GestureDetector(
      onTap: enabled ? onPressed : null,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 12 : 16,
            vertical: compact ? 9 : 13,
          ),
          decoration: BoxDecoration(
            color: background,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: compact ? 16 : 18, color: color),
                const SizedBox(width: 8),
              ],
              Text(
                label.toUpperCase(),
                style: TacType.mono(
                  size: compact ? 9.5 : 10.5,
                  weight: FontWeight.w700,
                  color: color,
                  letterSpacing: 0.6,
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
