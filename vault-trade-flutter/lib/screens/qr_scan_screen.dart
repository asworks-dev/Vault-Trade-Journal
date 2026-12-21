// Vault Trade Journal — local-first trading journal.
// Copyright (c) 2026 AS Works.
// Licensed under the GNU General Public License v3.0 only. See LICENSE.
// Made by AS Works.
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme/tokens.dart';
import '../widgets/ui.dart';

/// Camera QR scanner. Returns the first QR payload to the sync screen.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final MobileScannerController _scanner = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _handled = false;
  bool _torch = false;

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.trim().isNotEmpty) {
        _handled = true;
        Navigator.of(context).pop(raw.trim());
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.vp;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _scanner, onDetect: _onDetect),
          Container(color: Colors.black.withValues(alpha: 0.38)),
          Center(
            child: SizedBox(
              width: 258,
              height: 258,
              child: CustomPaint(painter: _ScanFramePainter(context.vp.accent)),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Row(
                    children: [
                      _ScannerButton(icon: Icons.close_rounded, semanticLabel: 'Close scanner', onTap: () => Navigator.of(context).maybePop()),
                      const Spacer(),
                      _ScannerButton(
                        icon: _torch ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                        semanticLabel: _torch ? 'Turn torch off' : 'Turn torch on',
                        onTap: () async {
                          try {
                            await _scanner.toggleTorch();
                            if (mounted) setState(() => _torch = !_torch);
                          } catch (_) {}
                        },
                      ),
                    ],
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Text(
                      'Point the camera at the QR code on the other device',
                      textAlign: TextAlign.center,
                      style: context.sans(size: 14, weight: FontWeight.w700, color: Colors.white, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Text(
                      'Keep the whole code inside the frame. The invite expires after five minutes.',
                      textAlign: TextAlign.center,
                      style: context.sans(size: 12, weight: FontWeight.w500, color: Colors.white70, height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 30),
                  // Keeps the theme getter referenced for consistent analyzer use.
                  Text('Vault Trade sync', style: context.mono(size: 10, color: p.accent)),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Round dark button for the camera overlay: white icon on translucent black.
class _ScannerButton extends StatelessWidget {
  const _ScannerButton({required this.icon, required this.semanticLabel, required this.onTap});
  final IconData icon;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      excludeSemantics: true,
      haptic: true,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 22, color: Colors.white),
      ),
    );
  }
}

class _ScanFramePainter extends CustomPainter {
  _ScanFramePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const len = 30.0;
    const r = 22.0;
    final w = size.width;
    final h = size.height;
    // Top-left
    canvas.drawPath(Path()
      ..moveTo(0, len)
      ..lineTo(0, r)
      ..quadraticBezierTo(0, 0, r, 0)
      ..lineTo(len, 0), paint);
    // Top-right
    canvas.drawPath(Path()
      ..moveTo(w - len, 0)
      ..lineTo(w - r, 0)
      ..quadraticBezierTo(w, 0, w, r)
      ..lineTo(w, len), paint);
    // Bottom-right
    canvas.drawPath(Path()
      ..moveTo(w, h - len)
      ..lineTo(w, h - r)
      ..quadraticBezierTo(w, h, w - r, h)
      ..lineTo(w - len, h), paint);
    // Bottom-left
    canvas.drawPath(Path()
      ..moveTo(len, h)
      ..lineTo(r, h)
      ..quadraticBezierTo(0, h, 0, h - r)
      ..lineTo(0, h - len), paint);
  }

  @override
  bool shouldRepaint(covariant _ScanFramePainter old) => old.color != color;
}
