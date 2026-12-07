import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/radio_controller.dart';
import '../widgets/tactical_background.dart';

class BootScreen extends StatelessWidget {
  const BootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<RadioController>();
    final notice = controller.notice;
    return Scaffold(
      backgroundColor: TacColors.bg,
      body: Stack(
        children: [
          const Positioned.fill(child: TacticalBackground()),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                children: [
                  const Spacer(),
                  _BootMark(),
                  const SizedBox(height: 26),
                  Text(
                    'TACTICAL',
                    style: TacType.display(size: 54, letterSpacing: 10),
                  ),
                  Text(
                    'RADIO',
                    style: TacType.display(
                      size: 54,
                      letterSpacing: 18,
                      color: TacColors.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'SECURE FIELD NETWORK',
                    style: TacType.mono(
                      size: 9,
                      color: TacColors.muted,
                      letterSpacing: 3.4,
                    ),
                  ),
                  const SizedBox(height: 46),
                  const SizedBox(
                    width: 190,
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      backgroundColor: TacColors.line,
                      color: TacColors.primary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'INIZIALIZZAZIONE SISTEMA',
                    style: TacType.mono(
                      size: 8.5,
                      color: TacColors.primaryDim,
                      letterSpacing: 2.2,
                    ),
                  ),
                  if (notice != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      notice,
                      textAlign: TextAlign.center,
                      style: TacType.body(size: 11.5, color: TacColors.amber),
                    ),
                  ],
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      _BootFlag(label: 'RELAY'),
                      SizedBox(width: 18),
                      _BootFlag(label: 'AES-256'),
                      SizedBox(width: 18),
                      _BootFlag(label: 'PTT'),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'v1.3.0 · SELF-HOSTED',
                    style: TacType.mono(
                      size: 8,
                      color: TacColors.dim,
                      letterSpacing: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BootMark extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.45, end: 1),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOut,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Container(
            width: 94,
            height: 94,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: TacColors.primary.withValues(alpha: 0.5),
              ),
              boxShadow: [
                BoxShadow(
                  color: TacColors.primary.withValues(alpha: 0.16),
                  blurRadius: 30,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: child,
          ),
        );
      },
      child: const Icon(
        Icons.settings_input_antenna_rounded,
        size: 46,
        color: TacColors.primary,
      ),
    );
  }
}

class _BootFlag extends StatelessWidget {
  const _BootFlag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 4, height: 4, color: TacColors.primaryDim),
        const SizedBox(width: 6),
        Text(
          label,
          style: TacType.mono(
            size: 8,
            color: TacColors.dim,
            letterSpacing: 1.2,
          ),
        ),
      ],
    );
  }
}
