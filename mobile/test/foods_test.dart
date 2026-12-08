import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/auth/auth_session.dart';
import 'package:ghbot/core/api_client.dart';
import 'package:ghbot/core/database.dart';
import 'package:ghbot/food_log/entry.dart';
import 'package:ghbot/food_log/meal.dart';
import 'package:ghbot/foods/food.dart';
import 'package:ghbot/foods/foods_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Food _food(String id, String? nameAr, String? nameEn) =>
    Food(id: id, nameAr: nameAr, nameEn: nameEn, per100g: Nutrients.zero);

Map<String, Object?> _milkJson({
  Map<String, Object?> units = const {},
  Object? density,
}) => {
  'id': 'milk',
  'name_ar': 'حليب',
  'name_en': 'Milk',
  'calories': 61.0,
  'protein': 3.3,
  'carbs': 4.8,
  'fat': 3.3,
  'units': units,
  'density': density,
  'barcode': null,
  'own': false,
  'deleted': false,
  'revision': 0,
};

void main() {
  test('units and density from the API become thousandths, units in the '
      "app's order, and codes the app has no name for are dropped", () {
    final food = Food.fromJson(
      _milkJson(
        units: {'cup': 245.0, 'spoon': 5, 'piece': 123.0, 'glass': 0.0},
        density: 1.031,
      ),
    );

    expect(food.units, {'cup': 245000, 'piece': 123000});
    expect(food.orderedUnits, [('piece', 123000), ('cup', 245000)]);
    expect(food.density, 1031);
  });

  test('a food with no density, or one that is 0, has none', () {
    expect(Food.fromJson(_milkJson()).density, isNull);
    expect(Food.fromJson(_milkJson(density: 0.0)).density, isNull);
    expect(Food.fromJson(_milkJson()).units, isEmpty);
  });

  test('values from the API become tenths, rounded, not truncated', () {
    final food = Food.fromJson({
      'id': 'rice',
      'name_ar': 'أرز أبيض مطبوخ',
      'name_en': null,
      'calories': 130.0,
      'protein': 2.7,
      'carbs': 28.2,
      'fat': 0.3,
      'units': <String, Object?>{},
      'density': null,
      'barcode': null,
      'own': false,
      'deleted': false,
      'revision': 0,
    });

    expect(
      [
        food.per100g.calories,
        food.per100g.protein,
        food.per100g.carbs,
        food.per100g.fat,
      ],
      [1300, 27, 282, 3],
    );
    expect(food.name('en'), 'أرز أبيض مطبوخ');
  });

  test('searches the server for the typed text', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.withData({'dev_subject': 'alice'});
    final searched = <String>[];
    final client = MockClient((request) async {
      if (request.url.path == '/dev/token') {
        return http.Response('{"access_token":"token"}', 200);
      }
      searched.add(request.url.queryParameters['q']!);
      return http.Response(
        jsonEncode([
          {
            'id': 'rice',
            'name_ar': 'أرز أبيض مطبوخ',
            'name_en': 'Cooked white rice',
            'calories': 130.0,
            'protein': 2.7,
            'carbs': 28.2,
            'fat': 0.3,
            'units': <String, Object?>{},
            'density': null,
            'barcode': null,
            'own': false,
            'deleted': false,
            'revision': 0,
          },
        ]),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    final session = AuthSession(
      ApiClient(client: client, baseUrl: 'https://backend.test'),
    );
    await session.restoreSignIn();

    final foods = await FoodsApi(session).search('أرز & rice');

    expect(searched, ['أرز & rice']);
    expect(foods.single.name('ar'), 'أرز أبيض مطبوخ');
  });

  test("an own food from the API is the server's copy, confirmed at its "
      'revision', () {
    final food = Food.fromJson({
      'id': 'maamoul',
      'name_ar': 'معمول بالتمر',
      'name_en': null,
      'calories': 442.0,
      'protein': 5.6,
      'carbs': 64.0,
      'fat': 18.2,
      'units': <String, Object?>{},
      'density': null,
      'barcode': '6251003451205',
      'own': true,
      'deleted': false,
      'revision': 3,
    });

    expect(
      [food.own, food.barcode, food.revision, food.sentRevision, food.refused],
      [true, '6251003451205', 3, 3, false],
    );
  });

  test('an own food the server says is deleted is deleted on the phone, '
      'and a live one is not', () {
    Map<String, Object?> maamoulJson({required bool deleted}) => {
      'id': 'maamoul',
      'name_ar': 'معمول بالتمر',
      'name_en': null,
      'calories': 442.0,
      'protein': 5.6,
      'carbs': 64.0,
      'fat': 18.2,
      'units': <String, Object?>{},
      'density': null,
      'barcode': null,
      'own': true,
      'deleted': deleted,
      'revision': 4,
    };

    expect(Food.fromJson(maamoulJson(deleted: true)).deleted, isTrue);
    expect(Food.fromJson(maamoulJson(deleted: false)).deleted, isFalse);
  });

  group('storing a food from the server', () {
    late AppDatabase database;

    setUp(() {
      database = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
    });
    tearDown(() => database.close());

    Food maamoul({
      required int revision,
      int? sentRevision,
      int calories = 0,
      bool refused = false,
      bool deleted = false,
    }) => Food(
      id: 'maamoul',
      nameAr: 'معمول بالتمر',
      nameEn: null,
      per100g: Nutrients(calories: calories, protein: 0, carbs: 0, fat: 0),
      own: true,
      revision: revision,
      sentRevision: sentRevision ?? revision,
      refused: refused,
      deleted: deleted,
    );

    Future<Food> stored() async =>
        (await database.select(database.foodTable).get()).single;

    for (final refused in [false, true]) {
      test("doesn't overwrite an own food with a change the server hasn't "
          'confirmed, ${refused ? '' : 'not '}refused', () async {
        await database.storeFood(
          maamoul(revision: 2, sentRevision: 1, refused: refused),
        );

        await database.storeFood(maamoul(revision: 1, calories: 4420));

        final food = await stored();
        expect([food.revision, food.sentRevision], [2, 1]);
        expect([food.refused, food.per100g.calories], [refused, 0]);
      });
    }

    test('keeps whether the server says the own food is deleted', () async {
      await database.storeFood(maamoul(revision: 3, deleted: true));

      expect((await stored()).deleted, isTrue);
    });

    for (final refused in [false, true]) {
      test("a deleted copy replaces an own food with a change the server "
          "hasn't confirmed, ${refused ? '' : 'not '}refused: the delete "
          'wins', () async {
        await database.storeFood(
          maamoul(revision: 2, sentRevision: 1, refused: refused),
        );

        await database.storeFood(maamoul(revision: 1, deleted: true));

        final food = await stored();
        expect([food.deleted, food.revision, food.refused], [true, 1, false]);
      });
    }

    test('a live copy never replaces a deleted own food, so a stale copy '
        'logged from an open screen cannot undo the delete', () async {
      await database.storeFood(maamoul(revision: 1));
      await database.deleteOwnFood('maamoul');
      await database.customStatement('UPDATE foods SET sent_revision = 2');

      await database.logEntry(
        food: maamoul(revision: 1, calories: 4420),
        meal: const DiaryMeal(Meal.lunch),
        amount: const EntryAmount.grams(500),
        diaryDay: '2026-11-23',
        loggedAt: DateTime.utc(2026, 11, 23, 10),
      );

      final food = await stored();
      expect(
        [food.deleted, food.revision, food.per100g.calories],
        [true, 2, 0],
      );
      expect(await database.entriesToSend(), hasLength(1));
    });

    test('a stale live copy never replaces a newer confirmed own food or '
        'lowers its acknowledgement, and an entry logged from it keeps the '
        "copy's values", () async {
      await database.storeFood(maamoul(revision: 2, calories: 4420));

      await database.logEntry(
        food: maamoul(revision: 1, sentRevision: 0, calories: 1000),
        meal: const DiaryMeal(Meal.lunch),
        amount: const EntryAmount.grams(500),
        diaryDay: '2026-11-23',
        loggedAt: DateTime.utc(2026, 11, 23, 10),
      );

      final food = await stored();
      expect(
        [food.revision, food.sentRevision, food.per100g.calories],
        [2, 2, 4420],
      );
      final entry = (await database.unsentEntries()).single;
      expect(entry.per100g.calories, 1000);
    });

    test('replaces a confirmed own food', () async {
      await database.storeFood(maamoul(revision: 1));

      await database.storeFood(maamoul(revision: 2, calories: 4420));

      final food = await stored();
      expect([food.revision, food.sentRevision], [2, 2]);
      expect(food.per100g.calories, 4420);
    });
  });

  group('the offline filter', () {
    late AppDatabase database;

    setUp(() async {
      database = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      for (final food in [
        _food('rice', 'أرز أبيض مطبوخ', 'Cooked white rice'),
        _food('labneh', 'لبنة', null),
        _food('oil', null, 'Olive oil 100%'),
        _food('caramel', 'كريم كراميل', 'Créme Caramel'),
      ]) {
        await database.storeFood(food);
      }
    });
    tearDown(() => database.close());

    Future<List<String>> ids(String query) async => [
      for (final food in await database.searchStoredFoods(query)) food.id,
    ];

    test('finds a food that contains the text in either name', () async {
      expect(await ids('أبيض'), ['rice']);
      expect(await ids('white'), ['rice']);
      expect(await ids('لبن'), ['labneh']);
    });

    test('ignores case', () async {
      expect(await ids('RICE'), ['rice']);
      expect(await ids('CRÉME'), ['caramel']);
    });

    test('takes % and _ as plain text', () async {
      expect(await ids('0%'), ['oil']);
      expect(await ids('%'), ['oil']);
      expect(await ids('_'), isEmpty);
    });
  });

  group('finding a stored food by its barcode', () {
    late AppDatabase database;

    setUp(() {
      database = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
    });
    tearDown(() => database.close());

    Food withBarcode(String id, String? barcode, {bool own = false}) => Food(
      id: id,
      nameAr: null,
      nameEn: id,
      per100g: Nutrients.zero,
      own: own,
      barcode: barcode,
      revision: own ? 1 : 0,
      sentRevision: own ? 1 : 0,
    );

    Future<String?> found(String code) async =>
        (await database.findStoredFoodByBarcode(code))?.id;

    test('a code is its own twin, or the same code with a leading 0', () {
      expect(barcodeTwins('6251003451205'), ['6251003451205']);
      expect(barcodeTwins('012345678905'), ['012345678905', '0012345678905']);
      expect(barcodeTwins('0012345678905'), ['0012345678905', '012345678905']);
      expect(barcodeTwins('96385074'), ['96385074']);
    });

    test('finds a food by its barcode, and nothing for another', () async {
      await database.storeFood(withBarcode('labneh', '6251003451205'));

      expect(await found('6251003451205'), 'labneh');
      expect(await found('6251003451206'), isNull);
    });

    test(
      'a 12-digit code and the same code with a leading 0 are one',
      () async {
        await database.storeFood(withBarcode('wide', '0012345678905'));
        await database.storeFood(withBarcode('narrow', '987654321098'));

        expect(await found('012345678905'), 'wide');
        expect(await found('0987654321098'), 'narrow');
      },
    );

    test('an own food wins over a catalog food with the larger ID', () async {
      await database.storeFood(withBarcode('z-catalog', '6251003451205'));
      await database.storeFood(
        withBarcode('a-own', '6251003451205', own: true),
      );

      expect(await found('6251003451205'), 'a-own');
    });

    test('of two own foods, the one with the larger ID wins', () async {
      const older = '019ae3f0-0000-7000-8000-000000000001';
      const newer = '019ae3f0-0001-7000-8000-000000000001';
      await database.storeFood(withBarcode(newer, '6251003451205', own: true));
      await database.storeFood(withBarcode(older, '6251003451205', own: true));

      expect(await found('6251003451205'), newer);
    });
  });

  test('recent foods take the newest entry when two share a second', () async {
    final database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(database.close);
    final second = DateTime.utc(2026, 11, 23, 12);
    for (final (id, foodId, grams, calories, milliseconds) in [
      ('entry-1', 'rice', 1000, 1300, 100),
      ('entry-2', 'oil', 100, 884, 500),
      ('entry-3', 'rice', 2000, 2600, 900),
    ]) {
      await database.storeFood(_food(foodId, null, foodId));
      await database
          .into(database.foodLogEntryTable)
          .insert(
            FoodLogEntryTableCompanion.insert(
              id: id,
              foodId: foodId,
              meal: Meal.lunch,
              diaryDay: '2026-11-23',
              grams: grams,
              caloriesPer100g: 0,
              proteinPer100g: 0,
              carbsPer100g: 0,
              fatPer100g: 0,
              calories: calories,
              protein: 0,
              carbs: 0,
              fat: 0,
              loggedAt: second.add(Duration(milliseconds: milliseconds)),
            ),
          );
    }

    final recent = await database.watchRecentFoods().first;

    expect(
      [
        for (final (:food, :amount, :calories) in recent)
          (food.id, amount.grams, calories),
      ],
      [('rice', 2000, 2600), ('oil', 100, 884)],
    );
  });
}
