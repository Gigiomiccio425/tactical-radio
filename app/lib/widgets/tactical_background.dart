import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// Fondo FIELD: carta chiara con curve di livello appena visibili.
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
        painter: _FieldPainter(),
        child: SizedBox.expand(),
      ),
    );
  }
}

class _FieldPainter extends CustomPainter {
  const _FieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final contour = Paint()
      ..color = TacColors.primary.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 9; i++) {
      final inset = 18.0 + i * 34;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(size.width * 0.82, size.height * 0.18),
          width: size.width * 0.9 + inset,
          height: size.height * 0.42 + inset,
        ),
        contour,
      );
    }

    final hair = Paint()
      ..color = TacColors.text.withValues(alpha: 0.025)
      ..strokeWidth = 0.7;
    for (var x = 0.0; x < size.width; x += 56) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), hair);
    }
    for (var y = 0.0; y < size.height; y += 56) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), hair);
    }

    final warm = Paint()
      ..shader = RadialGradient(
        colors: [TacColors.action.withValues(alpha: 0.045), Colors.transparent],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.05, size.height * 0.92),
          radius: size.width * 0.8,
        ),
      );
    canvas.drawRect(Offset.zero & size, warm);

    final green = Paint()
      ..shader = RadialGradient(
        colors: [TacColors.primary.withValues(alpha: 0.04), Colors.transparent],
      ).createShader(
        Rect.fromCircle(
          center: Offset(size.width * 0.9, -40),
          radius: size.width * 0.7,
        ),
      );
    canvas.drawRect(Offset.zero & size, green);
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
