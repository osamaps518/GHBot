import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/auth/auth_session.dart';
import 'package:ghbot/core/api_client.dart';
import 'package:ghbot/core/database.dart';
import 'package:ghbot/foods/barcode_lookup.dart';
import 'package:ghbot/foods/food.dart';
import 'package:ghbot/foods/foods_api.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

const _labnehJson = {
  'id': 'labneh',
  'name_ar': 'لبنة',
  'name_en': 'Labneh',
  'calories': 190.0,
  'protein': 6.0,
  'carbs': 4.0,
  'fat': 17.0,
  'units': <String, Object?>{},
  'density': null,
  'barcode': '6251003451205',
  'own': false,
  'revision': 0,
};

void main() {
  late FakeBackend backend;
  late AppDatabase database;
  late FoodsApi foodsApi;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    backend = FakeBackend()..foods = [riceJson, oilJson, _labnehJson];
    final session = AuthSession(
      ApiClient(client: backend.client, baseUrl: 'http://backend.test'),
    );
    await session.signIn('alice');
    foodsApi = FoodsApi(session);
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(database.close);
    backend.requests.clear();
  });

  Future<BarcodeLookup> lookUp(String code) =>
      lookUpBarcode(code, database: database, foodsApi: foodsApi);

  Matcher found(String id) =>
      isA<BarcodeFound>().having((result) => result.food.id, 'food', id);

  Iterable<http.Request> barcodeRequests() => backend.requests.where(
    (request) => request.url.path.startsWith('/foods/barcode/'),
  );

  test('a food on the phone is found without asking the server, even '
      'online', () async {
    await database.storeFood(Food.fromJson(_labnehJson));

    expect(await lookUp('6251003451205'), found('labneh'));
    expect(barcodeRequests(), isEmpty);
  });

  test('a food only the server has is found by asking it', () async {
    expect(await lookUp('6251003451205'), found('labneh'));
    expect(
      [
        for (final request in backend.requests)
          '${request.method} '
              '${request.url.path}',
      ],
      ['GET /foods/barcode/6251003451205'],
    );
  });

  test('the server answering 404 is a code that is not found', () async {
    expect(await lookUp('6251003451206'), isA<BarcodeNotFound>());
    expect(
      [
        for (final request in backend.requests)
          '${request.method} '
              '${request.url.path}',
      ],
      ['GET /foods/barcode/6251003451206'],
    );
  });

  test('no connection is a failed lookup', () async {
    backend.offline = true;

    expect(await lookUp('6251003451205'), isA<BarcodeLookupFailed>());
    expect(barcodeRequests(), hasLength(1));
  });

  test('a server error is a failed lookup', () async {
    backend.intercept = (request) =>
        request.url.path.startsWith('/foods/barcode/')
        ? http.Response('', 500)
        : null;

    expect(await lookUp('6251003451205'), isA<BarcodeLookupFailed>());
    expect(barcodeRequests(), hasLength(1));
  });

  test('a food on the phone is found offline', () async {
    await database.storeFood(Food.fromJson(_labnehJson));
    backend.offline = true;

    expect(await lookUp('6251003451205'), found('labneh'));
    expect(barcodeRequests(), isEmpty);
  });
}
