import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

class TacticalBackground extends StatelessWidget {
  const TacticalBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [TacColors.bg, TacColors.bgDeep],
        ),
      ),
      child: CustomPaint(
        painter: _GridPainter(),
        child: SizedBox.expand(),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = TacColors.primary.withValues(alpha: 0.024)
      ..strokeWidth = 0.6;
    for (var x = 0.0; x < size.width; x += 40) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = 0.0; y < size.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Griglia maggiore ogni 5 celle: fa sembrare il fondo una mappa di sala
    // operativa invece di un gradiente generico.
    final major = Paint()
      ..color = TacColors.primary.withValues(alpha: 0.05)
      ..strokeWidth = 0.8;
    for (var x = 0.0; x < size.width; x += 200) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), major);
    }
    for (var y = 0.0; y < size.height; y += 200) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), major);
    }

    // Scanline sottili, appena percettibili.
    final scan = Paint()
      ..color = Colors.black.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (var y = 0.0; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), scan);
    }

    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          TacColors.primary.withValues(alpha: 0.055),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.8, size.height * 0.05),
          radius: size.width * 0.7,
        ),
      );
    canvas.drawRect(Offset.zero & size, glowPaint);

    final bottomGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          TacColors.amber.withValues(alpha: 0.025),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.1, size.height),
          radius: size.width * 0.55,
        ),
      );
    canvas.drawRect(Offset.zero & size, bottomGlow);

    // Vignettatura: bordi più scuri, centro leggibile.
    final vignette = Paint()
      ..shader = const RadialGradient(
        radius: 0.95,
        colors: [Colors.transparent, Color(0x99000000)],
        stops: [0.55, 1],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, vignette);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class TacticalScaffold extends StatelessWidget {
  const TacticalScaffold({
    super.key,
    required this.child,
    this.appBar,
    this.bottomNavigationBar,
    this.resizeToAvoidBottomInset = true,
  });

  final Widget child;
  final PreferredSizeWidget? appBar;
  final Widget? bottomNavigationBar;
  final bool resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TacColors.bg,
      appBar: appBar,
      bottomNavigationBar: bottomNavigationBar,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: Stack(
        children: [
          const Positioned.fill(child: TacticalBackground()),
          SafeArea(child: child),
        ],
      ),
    );
  }
}
