import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/database.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import 'barcode_lookup.dart';
import 'food.dart';
import 'foods_api.dart';
import 'own_food_form_screen.dart';

/// Why the camera couldn't start.
enum CameraProblem { permissionDenied, other }

/// The camera that reads barcodes: a widget that calls [onCode] with each
/// code it reads, and [onProblem] when it can't start. The real one is a
/// parameter of [BarcodeScanScreen] so a test can stand in for it.
typedef BarcodeCamera = Widget Function({
  required ValueChanged<String> onCode,
  required ValueChanged<CameraProblem> onProblem,
});

/// What the screen shows besides its title.
sealed class _Shown {
  const _Shown();
}

/// The camera, ready to read a code.
final class _Camera extends _Shown {
  const _Camera();
}

/// A code no food has, or that couldn't be looked up ([failed]).
final class _CodeUnknown extends _Shown {
  const _CodeUnknown(this.code, {required this.failed});

  final String code;
  final bool failed;
}

/// The camera couldn't start, so there is nothing to scan.
final class _NoCamera extends _Shown {
  const _NoCamera(this.problem);

  final CameraProblem problem;
}

/// Reads a product's barcode with the camera and looks it up (decision 40).
/// A code that isn't 8 to 14 digits is ignored. It closes with the food
/// found. A code no food has, or that couldn't be looked up without a
/// connection, shows the code with "Add your food", which opens the form
/// with the code filled in and closes with the food saved, and "Search by
/// name", which closes with nothing, like Back. A camera that can't start
/// says why, with the same two buttons, the form starting without a
/// barcode.
class BarcodeScanScreen extends StatefulWidget {
  const BarcodeScanScreen({
    super.key,
    required this.database,
    required this.foodsApi,
    this.camera = scannerCamera,
  });

  final AppDatabase database;
  final FoodsApi foodsApi;
  final BarcodeCamera camera;

  @override
  State<BarcodeScanScreen> createState() => _BarcodeScanScreenState();
}

class _BarcodeScanScreenState extends State<BarcodeScanScreen> {
  _Shown _shown = const _Camera();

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
      case BarcodeNotFound():
        setState(() {
          _looking = false;
          _shown = _CodeUnknown(code, failed: false);
        });
      case BarcodeLookupFailed():
        setState(() {
          _looking = false;
          _shown = _CodeUnknown(code, failed: true);
        });
    }
  }

  void _onProblem(CameraProblem problem) =>
      setState(() => _shown = _NoCamera(problem));

  /// Opens the form, starting with [barcode], and closes with the food it
  /// saved. Back from the form stays here.
  Future<void> _addOwnFood(String? barcode) async {
    final food = await Navigator.push<Food>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            OwnFoodFormScreen(database: widget.database, barcode: barcode),
      ),
    );
    if (food != null && mounted && ModalRoute.of(context)!.isCurrent) {
      Navigator.pop(context, food);
    }
  }

  void _searchByName() => Navigator.pop(context);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.scanTitle)),
      body: SafeArea(
        top: false,
        child: switch (_shown) {
          _Camera() => _Scanning(
            camera: widget.camera(onCode: _onCode, onProblem: _onProblem),
            looking: _looking,
            onSearchByName: _searchByName,
          ),
          _CodeUnknown(:final code, :final failed) => _Unavailable(
            note: failed ? l10n.lookupFailedNote : null,
            code: code,
            title: failed ? l10n.lookupFailedTitle : l10n.barcodeNotFoundTitle,
            body: failed ? l10n.lookupFailedBody : l10n.barcodeNotFoundBody,
            footnote: failed ? l10n.lookupFailedHint : null,
            onAdd: () => _addOwnFood(code),
            onSearchByName: _searchByName,
          ),
          _NoCamera(:final problem) => _Unavailable(
            title: problem == CameraProblem.permissionDenied
                ? l10n.cameraDeniedTitle
                : l10n.cameraFailedTitle,
            body: problem == CameraProblem.permissionDenied
                ? l10n.cameraDeniedBody
                : l10n.cameraFailedBody,
            onAdd: () => _addOwnFood(null),
            onSearchByName: _searchByName,
          ),
        },
      ),
    );
  }
}

/// The phone's camera, reading only the formats of products: EAN-13, EAN-8,
/// UPC-A and UPC-E, so a QR code or any other code is ignored (decision 40).
Widget scannerCamera({
  required ValueChanged<String> onCode,
  required ValueChanged<CameraProblem> onProblem,
}) => _ScannerCamera(onCode: onCode, onProblem: onProblem);

/// Shows the camera and passes on what it reads. It stops the camera while
/// the app isn't in front and starts it again, which the scanner does by
/// itself only without a controller of our own. A start that fails is
/// passed on once, as [CameraProblem.permissionDenied] when the permission
/// was refused, otherwise as [CameraProblem.other].
class _ScannerCamera extends StatefulWidget {
  const _ScannerCamera({required this.onCode, required this.onProblem});

  final ValueChanged<String> onCode;
  final ValueChanged<CameraProblem> onProblem;

  @override
  State<_ScannerCamera> createState() => _ScannerCameraState();
}

class _ScannerCameraState extends State<_ScannerCamera>
    with WidgetsBindingObserver {
  final _controller = MobileScannerController(
    formats: const [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ],
  );
  var _problemSent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_sendProblem);
  }

  void _sendProblem() {
    final error = _controller.value.error;
    if (error == null || _problemSent) return;
    _problemSent = true;
    widget.onProblem(
      error.errorCode == MobileScannerErrorCode.permissionDenied
          ? CameraProblem.permissionDenied
          : CameraProblem.other,
    );
  }

  /// Does nothing before the permission is granted: the permission dialog
  /// itself sends the app to the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_controller.value.hasCameraPermission) return;
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_controller.start());
      case AppLifecycleState.inactive:
        unawaited(_controller.stop());
      case AppLifecycleState.hidden ||
          AppLifecycleState.paused ||
          AppLifecycleState.detached:
        break;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_sendProblem);
    super.dispose();
    unawaited(_controller.dispose());
  }

  @override
  Widget build(BuildContext context) {
    return MobileScanner(
      controller: _controller,
      onDetect: (capture) {
        for (final barcode in capture.barcodes) {
          if (barcode.rawValue case final code?) widget.onCode(code);
        }
      },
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: ColoredBox(
                color: scannerBackground,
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

/// A page that says why there is nothing to scan, with the two ways on:
/// "Add your food" and "Search by name". It can start with a [note], show
/// the scanned [code], and end with a [footnote].
class _Unavailable extends StatelessWidget {
  const _Unavailable({
    this.note,
    this.code,
    required this.title,
    required this.body,
    this.footnote,
    required this.onAdd,
    required this.onSearchByName,
  });

  final String? note;
  final String? code;
  final String title;
  final String body;
  final String? footnote;
  final VoidCallback onAdd;
  final VoidCallback onSearchByName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                if (note case final note?) _ConnectionNote(text: note),
                if (code case final code?) _CodeCard(code: code),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(title, style: theme.textTheme.titleLarge),
                      Text(
                        body,
                        style: theme.textTheme.bodyLarge!.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.addOwnFood),
                ),
                _SearchByNameButton(onPressed: onSearchByName),
                if (footnote case final footnote?)
                  Text(
                    footnote,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall!.copyWith(color: muted),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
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

/// "Couldn't connect." with the offline icon.
class _ConnectionNote extends StatelessWidget {
  const _ConnectionNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          spacing: 10,
          children: [
            Icon(Icons.wifi_off, color: muted),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodyMedium!
                    .copyWith(color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The scanned code, in digits that read left to right in both languages.
class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: Column(
          spacing: 10,
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              child: Icon(
                Icons.barcode_reader,
                size: 28,
                color: theme.colorScheme.onSurface,
              ),
            ),
            Text(
              AppLocalizations.of(context)!.scannedCode,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              code,
              textDirection: TextDirection.ltr,
              style: theme.textTheme.headlineSmall!.copyWith(
                letterSpacing: 1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
