import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/theme.dart';

class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key, this.title = 'SCANSIONA QR'});

  final String title;

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen>
    with SingleTickerProviderStateMixin {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: const [BarcodeFormat.qrCode],
    torchEnabled: false,
  );
  late final AnimationController _line;
  bool _handled = false;

  @override
  void initState() {
    super.initState();
    _line = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _line.dispose();
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) {
      return;
    }
    String? raw;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.isNotEmpty) {
        raw = value;
        break;
      }
    }
    if (raw == null) {
      return;
    }
    _handled = true;
    Navigator.of(context).pop(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),
          AnimatedBuilder(
            animation: _line,
            builder: (context, _) => CustomPaint(
              size: MediaQuery.sizeOf(context),
              painter: _ScannerOverlayPainter(progress: _line.value),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                      color: Colors.white,
                    ),
                    Expanded(
                      child: Text(
                        widget.title,
                        style: TacType.display(size: 20, letterSpacing: 1.6),
                      ),
                    ),
                    IconButton(
                      onPressed: () => unawaited(_controller.toggleTorch()),
                      icon: const Icon(Icons.flashlight_on_rounded),
                      color: TacColors.amber,
                    ),
                  ],
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(36, 0, 36, 48),
                  child: Text(
                    'Inquadra il QR generato dalla console del relay o il QR della chiave canale.',
                    textAlign: TextAlign.center,
                    style: TacType.mono(
                      size: 10,
                      color: Colors.white.withValues(alpha: 0.75),
                      height: 1.6,
                    ),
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

class _ScannerOverlayPainter extends CustomPainter {
  const _ScannerOverlayPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width * 0.68;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.45),
      width: side,
      height: side,
    );
    final shade = Paint()..color = Colors.black.withValues(alpha: 0.58);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, rect.top), shade);
    canvas.drawRect(Rect.fromLTWH(0, rect.bottom, size.width, size.height - rect.bottom), shade);
    canvas.drawRect(Rect.fromLTWH(0, rect.top, rect.left, rect.height), shade);
    canvas.drawRect(Rect.fromLTWH(rect.right, rect.top, size.width - rect.right, rect.height), shade);

    final border = Paint()
      ..color = TacColors.primary.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    const corner = 28.0;
    canvas.drawLine(rect.topLeft, rect.topLeft + const Offset(corner, 0), border);
    canvas.drawLine(rect.topLeft, rect.topLeft + const Offset(0, corner), border);
    canvas.drawLine(rect.topRight, rect.topRight + const Offset(-corner, 0), border);
    canvas.drawLine(rect.topRight, rect.topRight + const Offset(0, corner), border);
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft + const Offset(corner, 0), border);
    canvas.drawLine(rect.bottomLeft, rect.bottomLeft + const Offset(0, -corner), border);
    canvas.drawLine(rect.bottomRight, rect.bottomRight + const Offset(-corner, 0), border);
    canvas.drawLine(rect.bottomRight, rect.bottomRight + const Offset(0, -corner), border);

    final scanY = rect.top + rect.height * progress;
    final scanPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          TacColors.primary.withValues(alpha: 0.5),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(rect.left, scanY - 20, rect.width, 40));
    canvas.drawRect(Rect.fromLTWH(rect.left, scanY - 0.7, rect.width, 1.4), scanPaint);

    final gridPaint = Paint()
      ..color = TacColors.primary.withValues(alpha: 0.12)
      ..strokeWidth = 0.6;
    for (var i = 1; i < 6; i++) {
      final x = rect.left + rect.width * i / 6;
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), gridPaint);
      final y = rect.top + rect.height * i / 6;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), gridPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ScannerOverlayPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
