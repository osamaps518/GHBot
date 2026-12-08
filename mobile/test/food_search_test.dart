import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/auth/auth_session.dart';
import 'package:ghbot/core/api_client.dart';
import 'package:ghbot/core/database.dart';
import 'package:ghbot/core/theme.dart';
import 'package:ghbot/food_log/entry.dart';
import 'package:ghbot/food_log/meal.dart';
import 'package:ghbot/foods/barcode_scan_screen.dart';
import 'package:ghbot/foods/food.dart';
import 'package:ghbot/foods/food_search_screen.dart';
import 'package:ghbot/foods/foods_api.dart';
import 'package:ghbot/l10n/app_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

final english = lookupAppLocalizations(const Locale('en'));

AppDatabase _memoryDatabase() {
  final database = AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
  addTearDown(database.close);
  return database;
}

/// A database whose last-amount lookup waits for [lookup] to complete.
class _SlowDatabase extends AppDatabase {
  _SlowDatabase()
    : super(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );

  final lookup = Completer<void>();

  @override
  Future<EntryAmount?> lastAmount(String foodId) async {
    await lookup.future;
    return super.lastAmount(foodId);
  }
}

/// A database whose stores of a food wait for [hold], once it is set.
class _HeldStoreDatabase extends AppDatabase {
  _HeldStoreDatabase()
    : super(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );

  Completer<void>? hold;

  @override
  Future<void> storeFood(Food food) async {
    await hold?.future;
    return super.storeFood(food);
  }
}

/// A database where a pull stores the delete of [deleted] between the
/// search's read of the matching foods and its read of the deleted IDs.
class _DeleteBetweenReads extends AppDatabase {
  _DeleteBetweenReads()
    : super(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );

  Food? deleted;

  @override
  Future<Set<String>> deletedFoodIds() async {
    if (deleted case final food?) {
      deleted = null;
      await storeFood(
        Food(
          id: food.id,
          nameAr: food.nameAr,
          nameEn: food.nameEn,
          per100g: food.per100g,
          own: true,
          revision: food.revision,
          sentRevision: food.revision,
          deleted: true,
        ),
      );
    }
    return super.deletedFoodIds();
  }
}

/// Rice with a cup of 245 g and a piece of 123 g.
final _riceWithUnitsJson = {
  ...riceJson,
  'units': {'cup': 245.0, 'piece': 123.0},
};

/// What the search screen passed on when a food was chosen.
typedef _Chosen = ({String foodId, EntryAmount amount});

/// Opens the search screen on [database] (an in-memory one by default) for a
/// signed-in user, as the home screen, or pushed on [pushedOn] over a screen
/// saying "previous screen". Returns the database, the foods chosen, and the screen's
/// API.
Future<(AppDatabase, List<_Chosen>, FoodsApi)> _pumpSearch(
  WidgetTester tester,
  FakeBackend backend, {
  AppDatabase? database,
  GlobalKey<NavigatorState>? pushedOn,
  BarcodeCamera camera = scannerCamera,
}) async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.withData({'dev_subject': 'alice'});
  final session = AuthSession(
    ApiClient(client: backend.client, baseUrl: 'http://backend.test'),
  );
  await session.restoreSignIn();
  database ??= _memoryDatabase();
  final chosen = <_Chosen>[];
  final foodsApi = FoodsApi(session);
  Widget search() => FoodSearchScreen(
    title: 'Add to lunch',
    database: database!,
    foodsApi: foodsApi,
    camera: camera,
    onChosen: (food, amount) => chosen.add((foodId: food.id, amount: amount)),
  );
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: pushedOn,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('en'), Locale('ar')],
      theme: lightTheme,
      home: pushedOn == null ? search() : const Text('previous screen'),
    ),
  );
  if (pushedOn != null) {
    unawaited(
      pushedOn.currentState!.push(MaterialPageRoute(builder: (_) => search())),
    );
  }
  await tester.pumpAndSettle();
  return (database, chosen, foodsApi);
}

/// Adds home yogurt, from the mockups, as an own food on the phone.
Future<Food> _addYogurt(AppDatabase database) => database.addOwnFood(
  nameAr: 'لبن رائب منزلي',
  nameEn: 'Home yogurt',
  per100g: const Nutrients(calories: 650, protein: 35, carbs: 47, fat: 33),
  barcode: null,
);

/// Plain yogurt, a catalog food whose ID sorts before any UUID, so the own
/// food comes first only by being own.
const _yogurtJson = {
  'id': '000-yogurt',
  'name_ar': 'لبن رائب',
  'name_en': 'Yogurt',
  'calories': 61.0,
  'protein': 3.5,
  'carbs': 4.7,
  'fat': 3.3,
  'units': <String, Object?>{},
  'density': null,
  'barcode': null,
  'own': false,
  'deleted': false,
  'revision': 0,
};

/// The search result tile of the food named [name].
Finder _tile(String name) => find.widgetWithText(ListTile, name);

/// Whether the tile of [name] shows the own food badge.
bool _hasBadge(String name) => find
    .descendant(of: _tile(name), matching: find.text(english.ownFoodBadge))
    .evaluate()
    .isNotEmpty;

/// Types [text] and waits for the search to start and answer.
Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('online, shows the server results; a food starts at 100 g', (
    tester,
  ) async {
    final (_, chosen, _) = await _pumpSearch(tester, FakeBackend());

    await _search(tester, 'rice');
    expect(find.text('Cooked white rice'), findsOneWidget);
    expect(find.text('130 ${english.caloriesUnit}'), findsOneWidget);

    await tester.tap(find.text('Cooked white rice'));
    expect(chosen, [(foodId: 'rice', amount: const EntryAmount.grams(1000))]);
  });

  testWidgets("an older search's late answer doesn't replace a newer one", (
    tester,
  ) async {
    final backend = FakeBackend();
    final olderAnswer = Completer<void>();
    backend.holdSearches['o'] = olderAnswer;
    await _pumpSearch(tester, backend);

    // Not _search: settling would wait past the 5-second timeout.
    await tester.enterText(find.byType(TextField), 'o');
    await tester.pump(const Duration(milliseconds: 300));
    await _search(tester, 'oil');
    expect(find.text('Olive oil'), findsOneWidget);

    olderAnswer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Olive oil'), findsOneWidget);
    expect(find.text('Cooked white rice'), findsNothing);
  });

  testWidgets("offline, filters the phone's foods and says other foods need "
      'internet', (tester) async {
    final backend = FakeBackend()..offline = true;
    final (database, _, _) = await _pumpSearch(tester, backend);
    await database.storeFood(Food.fromJson(riceJson));

    await _search(tester, 'white');
    expect(find.text(english.searchOffline), findsOneWidget);
    expect(find.text('Cooked white rice'), findsOneWidget);

    await _search(tester, 'bread');
    expect(find.text(english.noResultsTitle('bread')), findsOneWidget);
  });

  testWidgets('before typing, shows recently logged foods, newest first, '
      'each with the grams it was last logged with', (tester) async {
    final (database, chosen, _) = await _pumpSearch(tester, FakeBackend());
    final noon = DateTime.utc(2026, 11, 23, 12);
    for (final (food, grams, minutes) in [
      (riceJson, 1500, 0),
      (oilJson, 123, 1),
      (riceJson, 1800, 2),
    ]) {
      await database.logEntry(
        food: Food.fromJson(food),
        meal: const DiaryMeal(Meal.lunch),
        amount: EntryAmount.grams(grams),
        diaryDay: '2026-11-23',
        loggedAt: noon.add(Duration(minutes: minutes)),
      );
    }
    await tester.pumpAndSettle();

    final rice = tester.getTopLeft(find.text('Cooked white rice'));
    final oil = tester.getTopLeft(find.text('Olive oil'));
    expect(rice.dy, lessThan(oil.dy));
    expect(find.text('180 ${english.gramsUnit}'), findsOneWidget);
    expect(find.text('12.3 ${english.gramsUnit}'), findsOneWidget);

    await tester.tap(find.text('Cooked white rice'));
    expect(chosen, [(foodId: 'rice', amount: const EntryAmount.grams(1800))]);
  });

  testWidgets('a food logged before starts at its last unit: a recent one at '
      'the count it had, today\'s weight; a found one at 1', (tester) async {
    final backend = FakeBackend()..foods = [_riceWithUnitsJson];
    final (database, chosen, _) = await _pumpSearch(tester, backend);
    await database.logEntry(
      food: Food.fromJson(_riceWithUnitsJson),
      meal: const DiaryMeal(Meal.lunch),
      amount: EntryAmount.unit('cup', 200, 240000),
      diaryDay: '2026-11-23',
      loggedAt: DateTime.utc(2026, 11, 23, 12),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cooked white rice'));
    await _search(tester, 'rice');
    await tester.tap(find.text('Cooked white rice'));
    await tester.pumpAndSettle();

    expect(chosen, [
      (foodId: 'rice', amount: EntryAmount.unit('cup', 200, 245000)),
      (foodId: 'rice', amount: EntryAmount.unit('cup', 100, 245000)),
    ]);
  });

  testWidgets('a food never logged starts at its first unit at 1', (
    tester,
  ) async {
    final backend = FakeBackend()..foods = [_riceWithUnitsJson];
    final (_, chosen, _) = await _pumpSearch(tester, backend);

    await _search(tester, 'rice');
    await tester.tap(find.text('Cooked white rice'));
    await tester.pumpAndSettle();

    expect(chosen, [
      (foodId: 'rice', amount: EntryAmount.unit('piece', 100, 123000)),
    ]);
  });

  testWidgets('two taps while the last amount is looked up choose the food '
      'once', (tester) async {
    final database = _SlowDatabase();
    final (_, chosen, _) = await _pumpSearch(
      tester,
      FakeBackend(),
      database: database,
    );
    await _search(tester, 'rice');

    await tester.tap(find.text('Cooked white rice'));
    await tester.tap(find.text('Cooked white rice'));
    database.lookup.complete();
    await tester.pumpAndSettle();

    expect(chosen, hasLength(1));
  });

  testWidgets('going back while the last amount is looked up chooses nothing '
      'and leaves the previous screen showing', (tester) async {
    final database = _SlowDatabase();
    final navigator = GlobalKey<NavigatorState>();
    final (_, chosen, _) = await _pumpSearch(
      tester,
      FakeBackend(),
      database: database,
      pushedOn: navigator,
    );
    await _search(tester, 'rice');

    await tester.tap(find.text('Cooked white rice'));
    navigator.currentState!.pop();
    await tester.pump();
    database.lookup.complete();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(chosen, isEmpty);
    expect(find.text('previous screen'), findsOneWidget);
  });

  testWidgets('offline, own foods show with the logged ones, first, with '
      'the badge', (tester) async {
    final backend = FakeBackend()..offline = true;
    final (database, _, _) = await _pumpSearch(tester, backend);
    await database.storeFood(Food.fromJson(_yogurtJson));
    await _addYogurt(database);

    await _search(tester, 'yogurt');

    expect(
      tester.getTopLeft(_tile('Home yogurt')).dy,
      lessThan(tester.getTopLeft(_tile('Yogurt')).dy),
    );
    expect(_hasBadge('Home yogurt'), isTrue);
    expect(_hasBadge('Yogurt'), isFalse);
  });

  testWidgets("online, the server's own foods have the badge", (tester) async {
    final backend = FakeBackend()..foods = [_yogurtJson];
    final (database, _, foodsApi) = await _pumpSearch(tester, backend);
    await foodsApi.send(database, await _addYogurt(database));

    await _search(tester, 'yogurt');

    expect(_hasBadge('Home yogurt'), isTrue);
    expect(_hasBadge('Yogurt'), isFalse);
  });

  /// Whether the tile of [name] has the error tint.
  bool tinted(WidgetTester tester, String name) =>
      tester.widget<ListTile>(_tile(name)).tileColor ==
      lightTheme.colorScheme.errorContainer;

  for (final offline in [false, true]) {
    testWidgets('${offline ? 'offline' : 'online'}, a refused own food shows '
        'first, tinted', (tester) async {
      final backend = FakeBackend()
        ..foods = [_yogurtJson]
        ..intercept = (request) => request.url.path.startsWith('/me/foods/')
            ? http.Response('{"detail": [{"type": "value_error"}]}', 422)
            : null;
      final (database, _, foodsApi) = await _pumpSearch(tester, backend);
      await database.storeFood(Food.fromJson(_yogurtJson));
      await foodsApi.send(database, await _addYogurt(database));
      backend.offline = offline;

      await _search(tester, 'yogurt');

      expect(
        find.text(english.searchOffline),
        offline ? findsOne : findsNothing,
      );
      expect(
        tester.getTopLeft(_tile('Home yogurt')).dy,
        lessThan(tester.getTopLeft(_tile('Yogurt')).dy),
      );
      expect(tinted(tester, 'Home yogurt'), isTrue);
      expect(tinted(tester, 'Yogurt'), isFalse);
    });
  }

  testWidgets("online, a refused change of a food the server has shows once, "
      "as the phone's copy, tinted", (tester) async {
    final backend = FakeBackend();
    final (database, _, foodsApi) = await _pumpSearch(tester, backend);
    final yogurt = await _addYogurt(database);
    await foodsApi.send(database, yogurt);
    final thick = await database.changeOwnFood(
      yogurt,
      nameAr: yogurt.nameAr,
      nameEn: 'Home yogurt, thick',
      per100g: yogurt.per100g,
      barcode: null,
    );
    backend.intercept = (request) => request.method == 'PUT'
        ? http.Response(
            jsonEncode({
              'detail': [
                {'type': 'value_error'},
              ],
            }),
            422,
          )
        : null;
    await foodsApi.send(database, thick);
    backend.intercept = null;

    await _search(tester, 'yogurt');

    expect(_tile('Home yogurt, thick'), findsOne);
    expect(find.text('Home yogurt'), findsNothing);
    expect(tinted(tester, 'Home yogurt, thick'), isTrue);
  });

  testWidgets("online, an own food deleted between the search's two local "
      'reads shows neither its old name nor its waiting change', (
    tester,
  ) async {
    final backend = FakeBackend()..foods = [_yogurtJson];
    final database = _DeleteBetweenReads();
    final (_, _, foodsApi) = await _pumpSearch(
      tester,
      backend,
      database: database,
    );
    final yogurt = await _addYogurt(database);
    await foodsApi.send(database, yogurt);
    await database.changeOwnFood(
      yogurt,
      nameAr: yogurt.nameAr,
      nameEn: 'Home yogurt, thick',
      per100g: yogurt.per100g,
      barcode: null,
    );
    database.deleted = yogurt;

    await _search(tester, 'yogurt');

    expect(_tile('Home yogurt'), findsNothing);
    expect(_tile('Home yogurt, thick'), findsNothing);
    expect(_tile('Yogurt'), findsOne);
  });

  testWidgets("online, an own food deleted on the phone doesn't show while "
      "the server still has it", (tester) async {
    final backend = FakeBackend()..foods = [_yogurtJson];
    final (database, _, foodsApi) = await _pumpSearch(tester, backend);
    final yogurt = await _addYogurt(database);
    await foodsApi.send(database, yogurt);
    await database.deleteOwnFood(yogurt.id);

    await _search(tester, 'yogurt');

    expect(backend.ownFoods[yogurt.id], containsPair('deleted', false));
    expect(_tile('Home yogurt'), findsNothing);
    expect(_tile('Yogurt'), findsOne);
  });

  /// The edit icon on the tile of [name].
  Finder editIcon(String name) => find.descendant(
    of: _tile(name),
    matching: find.byTooltip(english.changeFoodTooltip),
  );

  testWidgets('only own foods have the edit icon, in results and in recent '
      'foods; tapping it opens the form and chooses nothing', (tester) async {
    final backend = FakeBackend()..foods = [_yogurtJson];
    final (database, chosen, _) = await _pumpSearch(tester, backend);
    final yogurt = await _addYogurt(database);
    await database.logEntry(
      food: yogurt,
      meal: const DiaryMeal(Meal.lunch),
      amount: const EntryAmount.grams(1000),
      diaryDay: '2026-11-23',
      loggedAt: DateTime.utc(2026, 11, 23, 12),
    );
    await tester.pumpAndSettle();
    expect(editIcon('Home yogurt'), findsOne);

    await _search(tester, 'yogurt');
    expect(editIcon('Home yogurt'), findsOne);
    expect(editIcon('Yogurt'), findsNothing);

    await tester.tap(editIcon('Home yogurt'));
    await tester.pumpAndSettle();
    expect(find.text(english.editFood), findsOne);
    expect(chosen, isEmpty);
  });

  testWidgets('changing an own food from a result shows its new name in the '
      'results', (tester) async {
    final backend = FakeBackend();
    final (database, _, _) = await _pumpSearch(tester, backend);
    await _addYogurt(database);
    await _search(tester, 'yogurt');

    await tester.tap(editIcon('Home yogurt'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('nameEn')),
      'Thick yogurt',
    );
    await tester.tap(find.text(english.save));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(_tile('Home yogurt'), findsNothing);
    expect(_tile('Thick yogurt'), findsOne);
  });

  testWidgets('deleting an own food from a result removes it from the '
      'results and from recent foods', (tester) async {
    final backend = FakeBackend();
    final (database, _, _) = await _pumpSearch(tester, backend);
    final yogurt = await _addYogurt(database);
    await database.logEntry(
      food: yogurt,
      meal: const DiaryMeal(Meal.lunch),
      amount: const EntryAmount.grams(1000),
      diaryDay: '2026-11-23',
      loggedAt: DateTime.utc(2026, 11, 23, 12),
    );
    await _search(tester, 'yogurt');
    expect(_tile('Home yogurt'), findsOne);

    await tester.tap(editIcon('Home yogurt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(english.delete));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(english.delete),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(_tile('Home yogurt'), findsNothing);

    await tester.tap(find.byTooltip(english.clearSearch));
    await tester.pumpAndSettle();
    expect(_tile('Home yogurt'), findsNothing);
  });

  testWidgets('two taps on an edit icon while the food is stored open one '
      'form, and one Back returns to the search', (tester) async {
    final database = _HeldStoreDatabase();
    addTearDown(database.close);
    await _pumpSearch(tester, FakeBackend(), database: database);
    await _addYogurt(database);
    await _search(tester, 'yogurt');

    database.hold = Completer();
    await tester.tap(editIcon('Home yogurt'));
    await tester.tap(editIcon('Home yogurt'));
    database.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.text(english.editFood), findsOne);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text(english.editFood), findsNothing);
    expect(find.byType(FoodSearchScreen), findsOne);
  });

  testWidgets('a result deleted on the phone is gone before the refresh '
      'answers, and a catalog result stays', (tester) async {
    final backend = FakeBackend()..foods = [_yogurtJson];
    final (database, _, _) = await _pumpSearch(tester, backend);
    final yogurt = await _addYogurt(database);
    await _search(tester, 'yogurt');
    expect(_tile('Home yogurt'), findsOne);

    backend.holdSearches['yogurt'] = Completer();
    await database.deleteOwnFood(yogurt.id);
    await tester.pump(const Duration(milliseconds: 10));

    expect(_tile('Home yogurt'), findsNothing);
    expect(_tile('Yogurt'), findsOne);
    backend.holdSearches['yogurt']!.complete();
    await tester.pumpAndSettle();
    expect(_tile('Yogurt'), findsOne);
  });

  testWidgets('a result a pull deleted is gone without typing again', (
    tester,
  ) async {
    final backend = FakeBackend()..foods = [_yogurtJson];
    final (database, _, _) = await _pumpSearch(tester, backend);
    final yogurt = await _addYogurt(database);
    await _search(tester, 'yogurt');

    await database.storeFood(
      Food(
        id: yogurt.id,
        nameAr: yogurt.nameAr,
        nameEn: yogurt.nameEn,
        per100g: yogurt.per100g,
        own: true,
        revision: 2,
        sentRevision: 2,
        deleted: true,
      ),
    );
    await tester.pump(const Duration(milliseconds: 10));

    expect(_tile('Home yogurt'), findsNothing);
    expect(_tile('Yogurt'), findsOne);
  });

  testWidgets("online, the server's old copy of an own food renamed away "
      'from the query is not shown; the catalog food is', (tester) async {
    final backend = FakeBackend()..foods = [_yogurtJson];
    final (database, _, foodsApi) = await _pumpSearch(tester, backend);
    final yogurt = await _addYogurt(database);
    await foodsApi.send(database, yogurt);
    await database.changeOwnFood(
      yogurt,
      nameAr: null,
      nameEn: 'Apple',
      per100g: yogurt.per100g,
      barcode: null,
    );

    await _search(tester, 'yogurt');

    expect(backend.ownFoods[yogurt.id], containsPair('name_en', 'Home yogurt'));
    expect(_tile('Home yogurt'), findsNothing);
    expect(_tile('Apple'), findsNothing);
    expect(_tile('Yogurt'), findsOne);
  });

  testWidgets('saving a food before the typing delay ends asks the server '
      'once, and shows it', (tester) async {
    final backend = FakeBackend();
    final (database, _, _) = await _pumpSearch(tester, backend);

    await tester.enterText(find.byType(TextField), 'yogurt');
    await tester.pump(const Duration(milliseconds: 100));
    await _addYogurt(database);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(backend.requestsTo('GET', '/foods'), hasLength(1));
    expect(_tile('Home yogurt'), findsOne);
  });

  testWidgets("an own food the server sent, not on the phone yet, changes "
      'under its ID from a result', (tester) async {
    final backend = FakeBackend();
    final other = _memoryDatabase();
    final yogurt = await _addYogurt(other);
    final (database, _, foodsApi) = await _pumpSearch(tester, backend);
    await foodsApi.send(other, yogurt);
    expect(await database.select(database.foodTable).get(), isEmpty);
    await _search(tester, 'yogurt');

    await tester.tap(editIcon('Home yogurt'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('nameEn')),
      'Thick yogurt',
    );
    await tester.tap(find.text(english.save));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    final stored = await database.select(database.foodTable).getSingle();
    expect(
      [stored.id, stored.nameEn, stored.revision],
      [yogurt.id, 'Thick yogurt', 2],
    );
    expect(_tile('Thick yogurt'), findsOne);
  });

  group('adding a food', () {
    /// The text in the form's field with the key [key].
    String typed(WidgetTester tester, String key) =>
        tester.widget<TextField>(find.byKey(ValueKey(key))).controller!.text;

    Future<void> openForm(WidgetTester tester) async {
      await tester.tap(find.text(english.addOwnFood));
      await tester.pumpAndSettle();
    }

    testWidgets('with no results, the form starts with the typed name in its '
        'script, and the saved food is chosen at 100 g', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final (database, chosen, _) = await _pumpSearch(tester, FakeBackend());
      await _search(tester, 'قرص عيد');
      expect(find.text(english.noResultsBody), findsOneWidget);

      await openForm(tester);
      expect(typed(tester, 'nameAr'), 'قرص عيد');
      expect(typed(tester, 'nameEn'), isEmpty);
      for (final key in ['calories', 'protein', 'carbs', 'fat']) {
        await tester.enterText(find.byKey(ValueKey(key)), '10');
      }
      await tester.tap(find.text(english.save));
      await tester.pumpAndSettle();

      final food = (await database.unsentOwnFoods()).single;
      expect(chosen, [
        (foodId: food.id, amount: const EntryAmount.grams(1000)),
      ]);
    });

    testWidgets('below results too, online or offline; an English name '
        'starts in the English field', (tester) async {
      final backend = FakeBackend();
      final (database, _, _) = await _pumpSearch(tester, backend);
      await database.storeFood(Food.fromJson(riceJson));

      for (final (query, offline) in [('rice', false), ('white rice', true)]) {
        backend.offline = offline;
        await _search(tester, query);
        expect(find.text('Cooked white rice'), findsOneWidget);
        expect(find.text(english.cantFindIt), findsOneWidget);
      }

      await openForm(tester);
      expect(typed(tester, 'nameAr'), isEmpty);
      expect(typed(tester, 'nameEn'), 'white rice');
    });

    for (final (shown, previous) in [
      ('results', 'white rice'),
      ('no results', 'bread'),
    ]) {
      testWidgets('with $shown still showing, the form starts with the text '
          'typed since, before its search answers', (tester) async {
        final backend = FakeBackend()..offline = true;
        final (database, _, _) = await _pumpSearch(tester, backend);
        await database.storeFood(Food.fromJson(riceJson));
        await _search(tester, previous);

        // Before the 300 ms wait, so the last results still show.
        await tester.enterText(find.byType(TextField), '  Date maamoul ');
        await tester.pump();
        await openForm(tester);

        expect(typed(tester, 'nameEn'), 'Date maamoul');
      });
    }
  });

  group('scanning a barcode', () {
    late ValueChanged<String> scan;

    Widget camera({
      required ValueChanged<String> onCode,
      required ValueChanged<CameraProblem> onProblem,
    }) {
      scan = onCode;
      return const SizedBox.expand();
    }

    Future<void> openScanner(WidgetTester tester) async {
      await tester.tap(find.byTooltip(english.scanBarcode));
      await tester.pumpAndSettle();
    }

    testWidgets('a code the phone knows chooses its food like a tapped '
        'result: at its last unit, 1, with the food\'s weight', (tester) async {
      final riceWithBarcode = {
        ..._riceWithUnitsJson,
        'barcode': '6251003451205',
      };
      final (database, chosen, _) = await _pumpSearch(
        tester,
        FakeBackend()..foods = [riceWithBarcode],
        camera: camera,
      );
      await database.logEntry(
        food: Food.fromJson(riceWithBarcode),
        meal: const DiaryMeal(Meal.lunch),
        amount: EntryAmount.unit('cup', 200, 240000),
        diaryDay: '2026-11-23',
        loggedAt: DateTime.utc(2026, 11, 23, 12),
      );
      await tester.pumpAndSettle();

      await openScanner(tester);
      scan('6251003451205');
      await tester.pumpAndSettle();

      expect(chosen, [
        (foodId: 'rice', amount: EntryAmount.unit('cup', 100, 245000)),
      ]);
      expect(find.byType(FoodSearchScreen), findsOneWidget);
    });

    testWidgets('a code nobody has: the saved own food is chosen at 100 g, and '
        'the next scan finds it on the phone, offline too', (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final backend = FakeBackend();
      final (database, chosen, _) = await _pumpSearch(
        tester,
        backend,
        camera: camera,
      );
      await openScanner(tester);
      scan('6251234567898');
      await tester.pumpAndSettle();
      await tester.tap(find.text(english.addOwnFood));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('nameEn')), 'Biscuits');
      for (final key in ['calories', 'protein', 'carbs', 'fat']) {
        await tester.enterText(find.byKey(ValueKey(key)), '10');
      }
      await tester.tap(find.text(english.save));
      await tester.pumpAndSettle();

      final saved = (await database.unsentOwnFoods()).single;
      expect(saved.barcode, '6251234567898');
      expect(chosen, [
        (foodId: saved.id, amount: const EntryAmount.grams(1000)),
      ]);

      backend.offline = true;
      await openScanner(tester);
      scan('6251234567898');
      await tester.pumpAndSettle();

      expect(chosen.map((each) => each.foodId), [saved.id, saved.id]);
    });

    testWidgets('search by name comes back to the search with nothing chosen', (
      tester,
    ) async {
      final (_, chosen, _) = await _pumpSearch(
        tester,
        FakeBackend(),
        camera: camera,
      );
      await openScanner(tester);

      await tester.tap(find.text(english.searchByName));
      await tester.pumpAndSettle();

      expect(find.byType(FoodSearchScreen), findsOneWidget);
      expect(chosen, isEmpty);
    });

    testWidgets('the scan button stays beside the clear button', (
      tester,
    ) async {
      await _pumpSearch(tester, FakeBackend());

      await tester.enterText(find.byType(TextField), 'rice');
      await tester.pump();

      expect(find.byTooltip(english.scanBarcode), findsOneWidget);
      expect(find.byTooltip(english.clearSearch), findsOneWidget);
    });
  });
}
