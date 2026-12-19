import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/auth/auth_session.dart';
import 'package:ghbot/core/api_client.dart';
import 'package:ghbot/core/database.dart';
import 'package:ghbot/core/theme.dart';
import 'package:ghbot/foods/barcode_scan_screen.dart';
import 'package:ghbot/foods/food.dart';
import 'package:ghbot/foods/foods_api.dart';
import 'package:ghbot/l10n/app_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

/// Cooked rice with a barcode on its package.
final _packagedRiceJson = {...riceJson, 'barcode': '6251003451205'};

/// A scanner screen opened from a screen saying "previous screen", with a
/// camera the test drives through [scan].
class _Scanner {
  _Scanner(this.tester, this.backend, this.database);

  final WidgetTester tester;
  final FakeBackend backend;
  final AppDatabase database;

  /// What the scanner screen popped with, once it has.
  Food? popped;
  var closed = false;

  late ValueChanged<String> _onCode;
  late ValueChanged<CameraProblem> _onProblem;

  /// Reads [code] as the camera would, and doesn't wait for the lookup.
  Future<void> read(String code) async {
    _onCode(code);
    await tester.pump();
  }

  /// Reads [code] as the camera would, and waits for the lookup.
  Future<void> scan(String code) async {
    await read(code);
    await tester.pumpAndSettle();
  }

  /// Fails to start as the camera would.
  Future<void> fail(CameraProblem problem) async {
    _onProblem(problem);
    await tester.pump();
  }

  Widget _camera({
    required ValueChanged<String> onCode,
    required ValueChanged<CameraProblem> onProblem,
  }) {
    _onCode = onCode;
    _onProblem = onProblem;
    return const SizedBox.expand();
  }

  Future<void> open({
    Locale locale = const Locale('en'),
    TextScaler textScaler = TextScaler.noScaling,
  }) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({'dev_subject': 'alice'});
    final session = AuthSession(
      ApiClient(client: backend.client, baseUrl: 'http://backend.test'),
    );
    await session.restoreSignIn();
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        theme: lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        ),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              popped = await Navigator.push<Food>(
                context,
                MaterialPageRoute(
                  builder: (_) => BarcodeScanScreen(
                    database: database,
                    foodsApi: FoodsApi(session),
                    camera: _camera,
                  ),
                ),
              );
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }
}

void main() {
  final english = lookupAppLocalizations(const Locale('en'));
  late FakeBackend backend;
  late AppDatabase database;

  setUp(() {
    backend = FakeBackend()..foods = [_packagedRiceJson, oilJson];
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(database.close);
  });

  Future<_Scanner> openScanner(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final scanner = _Scanner(tester, backend, database);
    await scanner.open();
    return scanner;
  }

  testWidgets('a code found closes the scanner with its food', (tester) async {
    final scanner = await openScanner(tester);
    expect(find.text(english.scanHint), findsOneWidget);

    await scanner.scan('6251003451205');

    expect(scanner.popped?.id, 'rice');
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a code that is not 8 to 14 digits is ignored', (tester) async {
    final scanner = await openScanner(tester);

    await scanner.scan('1234567');
    await scanner.scan('123456789012345');
    await scanner.scan('12345678a');

    expect(backend.requests, isEmpty);
    expect(find.text(english.scanHint), findsOneWidget);
  });

  testWidgets('a code nobody has shows it with both ways on', (tester) async {
    final scanner = await openScanner(tester);

    await scanner.scan('6251234567898');

    expect(find.text('6251234567898'), findsOneWidget);
    expect(find.text(english.barcodeNotFoundTitle), findsOneWidget);
    expect(find.text(english.lookupFailedNote), findsNothing);
    expect(find.text(english.addOwnFood), findsOneWidget);
    expect(find.text(english.searchByName), findsOneWidget);
  });

  testWidgets('a lookup that failed says so, with the same two buttons', (
    tester,
  ) async {
    final scanner = await openScanner(tester);
    backend.intercept = (request) =>
        request.url.path.startsWith('/foods/barcode/')
        ? http.Response('', 500)
        : null;

    await scanner.scan('6251234567898');

    expect(find.text(english.lookupFailedNote), findsOneWidget);
    expect(find.text('6251234567898'), findsOneWidget);
    expect(find.text(english.lookupFailedTitle), findsOneWidget);
    expect(find.text(english.lookupFailedHint), findsOneWidget);
    expect(find.text(english.addOwnFood), findsOneWidget);
    expect(find.text(english.searchByName), findsOneWidget);
  });

  testWidgets('a lookup that failed stays until the trainee decides, and add '
      'keeps the code on the saved food', (tester) async {
    final scanner = await openScanner(tester);
    backend.offline = true;
    await scanner.scan('6251234567898');
    final requests = backend.requests.length;
    expect(find.text(english.lookupFailedTitle), findsOneWidget);

    backend.offline = false;
    await tester.pump(const Duration(minutes: 5));

    expect(find.text(english.lookupFailedTitle), findsOneWidget);
    expect(backend.requests, hasLength(requests));

    await tester.tap(find.text(english.addOwnFood));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('barcode')),
    );
    expect(field.controller!.text, '6251234567898');
    await tester.enterText(find.byKey(const ValueKey('nameEn')), 'Biscuits');
    for (final key in ['calories', 'protein', 'carbs', 'fat']) {
      await tester.enterText(find.byKey(ValueKey(key)), '10');
    }
    await tester.tap(find.text(english.save));
    await tester.pumpAndSettle();

    expect(scanner.popped?.barcode, '6251234567898');
    expect((await database.unsentOwnFoods()).single.barcode, '6251234567898');
  });

  testWidgets('a camera that fails during a lookup lets the lookup finish', (
    tester,
  ) async {
    final scanner = await openScanner(tester);
    backend.holdBarcode = Completer();
    await scanner.read('6251003451205');

    await scanner.fail(CameraProblem.other);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(english.addOwnFood), findsNothing);

    backend.holdBarcode!.complete();
    await tester.pumpAndSettle();

    expect(scanner.popped?.id, 'rice');
  });

  testWidgets('back from the form stays on the not found screen', (
    tester,
  ) async {
    final scanner = await openScanner(tester);
    await scanner.scan('6251234567898');
    await tester.tap(find.text(english.addOwnFood));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text(english.barcodeNotFoundTitle), findsOneWidget);
    expect(scanner.closed, isFalse);
  });

  for (final (problem, title, body) in [
    (
      CameraProblem.permissionDenied,
      english.cameraDeniedTitle,
      english.cameraDeniedBody,
    ),
    (CameraProblem.other, english.cameraFailedTitle, english.cameraFailedBody),
  ]) {
    testWidgets('a camera that $problem says why, with both ways on and no '
        'code', (tester) async {
      final scanner = await openScanner(tester);

      await scanner.fail(problem);

      expect(find.text(title), findsOneWidget);
      expect(find.text(body), findsOneWidget);
      expect(find.text(english.scannedCode), findsNothing);
      expect(find.text(english.searchByName), findsOneWidget);

      await tester.tap(find.text(english.addOwnFood));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('barcode')),
      );
      expect(field.controller!.text, isEmpty);
    });
  }

  testWidgets('search by name closes the scanner with nothing', (tester) async {
    final scanner = await openScanner(tester);
    await scanner.scan('6251234567898');

    await tester.tap(find.text(english.searchByName));
    await tester.pumpAndSettle();

    expect(scanner.closed, isTrue);
    expect(scanner.popped, isNull);
  });

  for (final (size, textScale, locale) in [
    (const Size(800, 360), 1.0, const Locale('en')),
    (const Size(800, 360), 1.0, const Locale('ar')),
    (const Size(320, 568), 2.0, const Locale('en')),
    (const Size(320, 568), 2.0, const Locale('ar')),
  ]) {
    testWidgets('the instructions stay reachable at $size with text at '
        '${textScale}x in $locale', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final l10n = lookupAppLocalizations(locale);
      final scanner = _Scanner(tester, backend, database);

      await scanner.open(
        locale: locale,
        textScaler: TextScaler.linear(textScale),
      );

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text(l10n.scanHint));
      await tester.ensureVisible(find.text(l10n.scanAutomatic));
      await tester.tap(find.text(l10n.searchByName));
      await tester.pumpAndSettle();
      expect(scanner.closed, isTrue);
    });
  }

  testWidgets('the screens build in Arabic', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final arabic = lookupAppLocalizations(const Locale('ar'));
    final scanner = _Scanner(tester, backend, database);
    await scanner.open(locale: const Locale('ar'));
    expect(find.text(arabic.scanHint), findsOneWidget);

    await scanner.scan('6251234567898');

    expect(find.text(arabic.barcodeNotFoundTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
