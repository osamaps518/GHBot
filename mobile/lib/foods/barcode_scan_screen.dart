import 'package:flutter/material.dart';

import '../core/database.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import 'barcode_lookup.dart';
import 'food.dart';
import 'foods_api.dart';

/// The camera that reads barcodes: a widget that calls [onCode] with each
/// code it reads. The real one is a parameter of [BarcodeScanScreen] so a
/// test can stand in for it.
typedef BarcodeCamera = Widget Function({required ValueChanged<String> onCode});

/// Reads a product's barcode with the camera and looks it up (decision 40).
/// A code that isn't 8 to 14 digits is ignored. It closes with the food
/// found, or with nothing on "Search by name", like Back.
class BarcodeScanScreen extends StatefulWidget {
  const BarcodeScanScreen({
    super.key,
    required this.database,
    required this.foodsApi,
    required this.camera,
  });

  final AppDatabase database;
  final FoodsApi foodsApi;
  final BarcodeCamera camera;

  @override
  State<BarcodeScanScreen> createState() => _BarcodeScanScreenState();
}

class _BarcodeScanScreenState extends State<BarcodeScanScreen> {
  /// Set while a code is looked up, so the codes read meanwhile are
  /// ignored.
  var _looking = false;

  Future<void> _onCode(String code) async {
    if (_looking || !ownFoodBarcodeFits(code)) return;
    setState(() => _looking = true);
    final result = await lookUpBarcode(
      code,
      database: widget.database,
      foodsApi: widget.foodsApi,
    );
    if (!mounted) return;
    switch (result) {
      case BarcodeFound(:final food):
        if (ModalRoute.of(context)!.isCurrent) Navigator.pop(context, food);
      case BarcodeNotFound() || BarcodeLookupFailed():
        setState(() => _looking = false);
    }
  }

  void _searchByName() => Navigator.pop(context);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.scanTitle)),
      body: _Scanning(
        camera: widget.camera(onCode: _onCode),
        looking: _looking,
        onSearchByName: _searchByName,
      ),
    );
  }
}

/// The camera with its frame and hint, a progress indicator over it while a
/// code is looked up, and "Search by name" below.
class _Scanning extends StatelessWidget {
  const _Scanning({
    required this.camera,
    required this.looking,
    required this.onSearchByName,
  });

  final Widget camera;
  final bool looking;
  final VoidCallback onSearchByName;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        spacing: 16,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: ColoredBox(
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    camera,
                    const _ScanGuide(),
                    if (looking)
                      const Center(
                        child: CircularProgressIndicator(color: scannerLine),
                      ),
                  ],
                ),
              ),
            ),
          ),
          _SearchByNameButton(onPressed: onSearchByName),
        ],
      ),
    );
  }
}

/// The frame to hold the barcode in, with its line, and what to do.
class _ScanGuide extends StatelessWidget {
  const _ScanGuide();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final text = Theme.of(context).textTheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 28,
        children: [
          const CustomPaint(size: Size(280, 170), painter: _ScanFramePainter()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              spacing: 4,
              children: [
                Text(
                  l10n.scanHint,
                  textAlign: TextAlign.center,
                  style: text.titleMedium!.copyWith(color: scannerInk),
                ),
                Text(
                  l10n.scanAutomatic,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium!.copyWith(
                    color: scannerInk.withValues(alpha: 0.72),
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

/// Four rounded corners and a line across the middle.
class _ScanFramePainter extends CustomPainter {
  const _ScanFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final corner = Path()
      ..moveTo(2, 34)
      ..lineTo(2, 16)
      ..arcToPoint(const Offset(16, 2), radius: const Radius.circular(14))
      ..lineTo(34, 2);
    final frame = Paint()
      ..color = scannerInk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final (x, y) in [(1.0, 1.0), (-1.0, 1.0), (-1.0, -1.0), (1.0, -1.0)]) {
      canvas
        ..save()
        ..translate(x < 0 ? size.width : 0, y < 0 ? size.height : 0)
        ..scale(x, y)
        ..drawPath(corner, frame)
        ..restore();
    }
    canvas.drawLine(
      Offset(24, size.height / 2),
      Offset(size.width - 24, size.height / 2),
      Paint()
        ..color = scannerLine
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ScanFramePainter oldDelegate) => false;
}

class _SearchByNameButton extends StatelessWidget {
  const _SearchByNameButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.search),
      label: Text(AppLocalizations.of(context)!.searchByName),
    );
  }
}
