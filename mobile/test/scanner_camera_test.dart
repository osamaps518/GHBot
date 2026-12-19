import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/foods/barcode_scan_screen.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// The platform side of the camera: records what the real camera widget
/// asks of it, and can hold a start until a test lets it finish.
class _FakePlatform extends MobileScannerPlatform {
  final starts = <StartOptions>[];
  var stops = 0;

  /// While set, the next start waits for it before it finishes.
  Completer<void>? holdStart;

  /// While set, a start fails with it.
  MobileScannerException? startError;

  @override
  Stream<BarcodeCapture?> get barcodesStream => const Stream.empty();

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Widget buildCameraView() => const SizedBox.expand();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    starts.add(startOptions);
    final hold = holdStart;
    holdStart = null;
    await hold?.future;
    if (startError case final error?) throw error;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(1080, 1920),
    );
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> dispose() async {}
}

void main() {
  late _FakePlatform platform;
  final problems = <CameraProblem>[];

  setUp(() {
    platform = _FakePlatform();
    problems.clear();
    MobileScannerPlatform.instance = platform;
    MobileScannerController.resetPlatformSessionOwner();
  });

  tearDown(MobileScannerController.resetPlatformSessionOwner);

  Future<void> openCamera(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: scannerCamera(onCode: (_) {}, onProblem: problems.add),
      ),
    );
    await tester.pumpAndSettle();
    expect(platform.starts, hasLength(1));
  }

  Future<void> goTo(WidgetTester tester, AppLifecycleState state) async {
    tester.binding.handleAppLifecycleStateChanged(state);
    await tester.pumpAndSettle();
  }

  testWidgets('a camera that is still starting when the app goes away again '
      'is stopped once it has started', (tester) async {
    await openCamera(tester);
    await goTo(tester, AppLifecycleState.inactive);
    final hold = platform.holdStart = Completer();
    await goTo(tester, AppLifecycleState.resumed);
    expect(platform.starts, hasLength(2));
    final stopsBefore = platform.stops;

    await goTo(tester, AppLifecycleState.inactive);
    hold.complete();
    await tester.pumpAndSettle();

    expect(platform.stops, stopsBefore + 1);
  });

  testWidgets('coming back while the camera is still starting does not start '
      'it a third time', (tester) async {
    await openCamera(tester);
    await goTo(tester, AppLifecycleState.inactive);
    final hold = platform.holdStart = Completer();
    await goTo(tester, AppLifecycleState.resumed);
    await goTo(tester, AppLifecycleState.inactive);
    await goTo(tester, AppLifecycleState.resumed);

    hold.complete();
    await tester.pump();

    expect(platform.starts, hasLength(2));
  });

  testWidgets('the camera reads only the formats of products', (tester) async {
    await openCamera(tester);

    expect(platform.starts.single.formats, [
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ]);
  });

  testWidgets('a refused permission is passed on once, as that', (
    tester,
  ) async {
    platform.startError = const MobileScannerException(
      errorCode: MobileScannerErrorCode.permissionDenied,
    );

    await openCamera(tester);

    expect(problems, [CameraProblem.permissionDenied]);
  });
}
