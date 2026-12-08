import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection, OrderingTerm;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/core/database.dart';
import 'package:ghbot/core/theme.dart';
import 'package:ghbot/food_log/amount_screen.dart';
import 'package:ghbot/food_log/entry.dart';
import 'package:ghbot/food_log/meal.dart';
import 'package:ghbot/foods/food.dart';
import 'package:ghbot/foods/own_food_form_screen.dart';
import 'package:ghbot/l10n/app_localizations.dart';

import 'fake_backend.dart';

final english = lookupAppLocalizations(const Locale('en'));
final _rice = Food.fromJson(riceJson);

/// Sent with its units out of order, as JSON does.
final _milk = Food.fromJson({
  ...riceJson,
  'id': 'milk',
  'name_en': 'Whole milk',
  'calories': 62.0,
  'units': {'cup': 245.0, 'piece': 123.0},
  'density': 1.031,
});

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

/// A database whose saves wait for [save] to complete.
class _SlowDatabase extends AppDatabase {
  _SlowDatabase()
    : super(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );

  final save = Completer<void>();

  @override
  Future<bool> logEntry({
    required Food food,
    required DiaryMeal meal,
    required EntryAmount amount,
    required String diaryDay,
    required DateTime loggedAt,
  }) async {
    await save.future;
    return super.logEntry(
      food: food,
      meal: meal,
      amount: amount,
      diaryDay: diaryDay,
      loggedAt: loggedAt,
    );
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

/// A database whose change of an own food waits for [gate].
class _HeldChangeDatabase extends AppDatabase {
  _HeldChangeDatabase()
    : super(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );

  final gate = Completer<void>();

  @override
  Future<Food> changeOwnFood(
    Food food, {
    required String? nameAr,
    required String? nameEn,
    required Nutrients per100g,
    required String? barcode,
  }) async {
    await gate.future;
    return super.changeOwnFood(
      food,
      nameAr: nameAr,
      nameEn: nameEn,
      per100g: per100g,
      barcode: barcode,
    );
  }
}

/// Opens the amount step in lunch, for [food] (rice) at [start] (150 g), from
/// a home screen, and returns what it closed with.
Future<List<bool?>> _pumpAmount(
  WidgetTester tester,
  AppDatabase database, {
  Food? food,
  EntryAmount start = const EntryAmount.grams(1500),
  Locale locale = const Locale('en'),
}) async {
  final closedWith = <bool?>[];
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('en'), Locale('ar')],
      theme: lightTheme,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => closedWith.add(
            await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => AmountScreen(
                  database: database,
                  food: food ?? _rice,
                  start: start,
                  diaryDay: '2026-11-23',
                  meal: const DiaryMeal(Meal.lunch),
                  meals: const [
                    DiaryMeal(Meal.breakfast),
                    DiaryMeal(Meal.lunch),
                    DiaryMeal(Meal.dinner),
                    DiaryMeal(Meal.extra, 'Pre-workout'),
                  ],
                ),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return closedWith;
}

/// The labels of every chip on screen, the unit chips first, then the meals.
List<String?> _chips(WidgetTester tester) => [
  for (final chip in tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)))
    (chip.label as Text).data,
];

void main() {
  for (final (typed, grams) in [
    ('150', 1500),
    ('37.5', 375),
    ('٣٧٫٥', 375),
    ('0.1', 1),
    ('5000', 50000),
    ('0', null),
    ('5000.1', null),
    ('1.25', null),
    ('-5', null),
    ('', null),
    ('abc', null),
  ]) {
    test('grams "$typed" are ${grams ?? 'refused'}', () {
      expect(parseGrams(typed), grams);
    });
  }

  test('logging saves the entry on the day it is given, with its totals, and '
      'keeps the food on the phone so search finds it offline', () async {
    final database = _memoryDatabase();

    await database.logEntry(
      food: _rice,
      meal: const DiaryMeal(Meal.lunch),
      amount: const EntryAmount.grams(1500),
      diaryDay: '2026-11-20',
      loggedAt: DateTime.utc(2026, 11, 24, 9, 30),
    );

    final entry = await database.select(database.foodLogEntryTable).getSingle();
    expect(entry.diaryDay, '2026-11-20');
    expect(
      entry.loggedAt.isAtSameMomentAs(DateTime.utc(2026, 11, 24, 9, 30)),
      isTrue,
    );
    expect(entry.totals.calories, 1950);

    expect((await database.searchStoredFoods('rice')).single.id, 'rice');
    final recent = (await database.watchRecentFoods().first).single;
    expect((recent.amount.grams, recent.calories), (1500, 1950));
  });

  test('a failed save keeps neither the entry nor the food change', () async {
    final database = _memoryDatabase();
    await database.storeFood(_rice);
    await database.customStatement(
      'CREATE TRIGGER refuse_entries BEFORE INSERT ON food_log_entries '
      "BEGIN SELECT RAISE(ABORT, 'refused'); END",
    );
    final changedRice = Food.fromJson({...riceJson, 'calories': 140.0});

    await expectLater(
      database.logEntry(
        food: changedRice,
        meal: const DiaryMeal(Meal.lunch),
        amount: const EntryAmount.grams(1500),
        diaryDay: '2026-11-23',
        loggedAt: DateTime.utc(2026, 11, 23, 12),
      ),
      throwsA(anything),
    );

    expect(await database.select(database.foodLogEntryTable).get(), isEmpty);
    final stored = (await database.searchStoredFoods('rice')).single;
    expect(stored.per100g.calories, 1300);
  });

  testWidgets('shows the totals for the grams, and + and − change them by 10', (
    tester,
  ) async {
    await _pumpAmount(tester, _memoryDatabase());
    expect(find.text('195'), findsOneWidget);
    expect(find.text('42 ${english.gramsUnit}'), findsOneWidget);

    await tester.tap(find.byTooltip(english.more));
    await tester.pump();
    expect(find.text('160'), findsOneWidget);
    expect(find.text('208'), findsOneWidget);

    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip(english.less));
      await tester.pump();
    }
    expect(find.text('140'), findsOneWidget);
  });

  testWidgets('− is off when one step would take the amount to zero or below, '
      'even when the number left would show as above zero', (tester) async {
    for (final start in [
      const EntryAmount.grams(95),
      EntryAmount.unit('cup', 25, 245000),
      EntryAmount.unit(mlUnit, 975, 1031),
    ]) {
      await _pumpAmount(tester, _memoryDatabase(), food: _milk, start: start);
      final less = find.widgetWithIcon(IconButton, Icons.remove);
      expect(tester.widget<IconButton>(less).onPressed, isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('tapping the chosen unit again keeps what was typed', (
    tester,
  ) async {
    await _pumpAmount(tester, _memoryDatabase(), food: _milk);
    await tester.tap(find.widgetWithText(ChoiceChip, 'cup'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '3');

    await tester.tap(find.widgetWithText(ChoiceChip, 'cup'));
    await tester.pump();

    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('offers the food\'s units in order, then grams, then ml with '
      'a density', (tester) async {
    await _pumpAmount(tester, _memoryDatabase(), food: _milk);

    expect(_chips(tester).take(5), [
      'piece',
      'cup',
      'grams',
      'millilitres',
      'Breakfast',
    ]);
  });

  testWidgets('a food without a density has no ml, and one without units '
      'only grams', (tester) async {
    final database = _memoryDatabase();
    await _pumpAmount(
      tester,
      database,
      food: Food.fromJson({
        ...riceJson,
        'units': {'cup': 245.0},
      }),
    );
    expect(_chips(tester).take(3), ['cup', 'grams', 'Breakfast']);

    await tester.pumpWidget(const SizedBox());
    await _pumpAmount(tester, database);
    expect(_chips(tester).take(2), ['grams', 'Breakfast']);
  });

  testWidgets('grams the server would refuse show an error and save nothing', (
    tester,
  ) async {
    final database = _memoryDatabase();
    final closedWith = await _pumpAmount(tester, database);

    await tester.enterText(find.byType(TextField), '1.25');
    await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
    await tester.pumpAndSettle();

    expect(find.text(english.errorGrams), findsOneWidget);
    expect(closedWith, isEmpty);
    expect(await database.watchRecentFoods().first, isEmpty);
  });

  testWidgets('picking cup and tapping + twice logs 2 cups, 490 g, with the '
      'cup\'s weight', (tester) async {
    final database = _memoryDatabase();
    await _pumpAmount(tester, database, food: _milk);

    await tester.tap(find.widgetWithText(ChoiceChip, 'cup'));
    await tester.pump();
    expect(find.text('cup'), findsNWidgets(2));
    await tester.tap(find.byTooltip(english.more));
    await tester.pump();
    expect(find.text('cups'), findsOneWidget);
    await tester.tap(find.byTooltip(english.more));
    await tester.pump();
    expect(find.text('304'), findsOneWidget);
    await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
    await tester.pumpAndSettle();

    final entry = await database.select(database.foodLogEntryTable).getSingle();
    expect(
      (entry.grams, entry.unit, entry.unitCount, entry.unitGrams),
      (4900, 'cup', 200, 245000),
    );
  });

  testWidgets('under the field, a unit says what one weighs and ml says what '
      'the typed ml weigh; grams say nothing', (tester) async {
    await _pumpAmount(tester, _memoryDatabase(), food: _milk);
    expect(find.textContaining('='), findsNothing);
    expect(find.textContaining('≈'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'cup'));
    await tester.pump();
    expect(find.text('1 cup = 245 g'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'millilitres'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '250');
    await tester.pump();
    expect(find.text('250 ml ≈ 258 g'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '2.5');
    await tester.pump();
    expect(find.text('2.5 ml ≈ 3 g'), findsOneWidget);
  });

  testWidgets('a count the server would refuse shows the count error and'
      'saves nothing; + stops at the 5000 g limit', (tester) async {
    final database = _memoryDatabase();
    final closedWith = await _pumpAmount(
      tester,
      database,
      food: _milk,
      start: EntryAmount.unit('cup', 2000, 245000),
    );

    await tester.tap(find.byTooltip(english.more));
    await tester.pump();
    expect(find.text('20'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '21');
    await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
    await tester.pumpAndSettle();

    expect(find.text(english.errorCount), findsOneWidget);
    expect(closedWith, isEmpty);
    expect(await database.watchRecentFoods().first, isEmpty);
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets('the count error shows in full on a 360 px screen and says '
        'the weight must round to 0.1 to 5000 g (${locale.languageCode})', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final l10n = lookupAppLocalizations(locale);
      final closedWith = await _pumpAmount(
        tester,
        _memoryDatabase(),
        food: Food.fromJson({...riceJson, 'density': 0.998}),
        locale: locale,
      );
      await tester.tap(find.widgetWithText(ChoiceChip, l10n.unitMlChip));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '0.01');

      await tester.tap(find.text(l10n.logButton(l10n.mealName('lunch'))));
      await tester.pumpAndSettle();

      expect(find.byType(AmountScreen), findsOneWidget);
      expect(closedWith, isEmpty);
      expect(l10n.errorCount, allOf(contains('0.1'), contains('5000')));
      final error = find.text(l10n.errorCount);
      expect(error, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(error).didExceedMaxLines,
        isFalse,
      );
    });
  }

  group('an own food', () {
    Future<Food> addDates(AppDatabase database) => database.addOwnFood(
      nameAr: null,
      nameEn: 'Date maamoul',
      per100g: const Nutrients(
        calories: 4420,
        protein: 56,
        carbs: 640,
        fat: 182,
      ),
      barcode: null,
    );

    testWidgets('has an edit icon; a catalog food does not', (tester) async {
      final database = _memoryDatabase();
      await _pumpAmount(tester, database);
      expect(find.byTooltip(english.changeFoodTooltip), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await _pumpAmount(tester, database, food: await addDates(database));
      expect(find.byTooltip(english.changeFoodTooltip), findsOne);
    });

    testWidgets('changed, it logs the new values and the entries logged '
        'before keep the old ones', (tester) async {
      final database = _memoryDatabase();
      final dates = await addDates(database);
      await database.logEntry(
        food: dates,
        meal: const DiaryMeal(Meal.lunch),
        amount: const EntryAmount.grams(1000),
        diaryDay: '2026-11-22',
        loggedAt: DateTime.utc(2026, 11, 22, 12),
      );
      final closedWith = await _pumpAmount(tester, database, food: dates);

      await tester.tap(find.byTooltip(english.changeFoodTooltip));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('calories')), '450');
      await tester.tap(find.text(english.save));
      await tester.pumpAndSettle();

      expect(find.text(english.caloriesPer100g('450')), findsOne);
      await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
      await tester.pumpAndSettle();

      expect(closedWith, [true]);
      final entries = await (database.select(
        database.foodLogEntryTable,
      )..orderBy([(entry) => OrderingTerm.asc(entry.diaryDay)])).get();
      expect(
        [for (final entry in entries) entry.per100g.calories],
        [4420, 4500],
      );
    });

    testWidgets('changed after Back, it still shows and logs the saved '
        'values at the same grams', (tester) async {
      final database = _HeldChangeDatabase();
      addTearDown(database.close);
      final dates = await addDates(database);
      final closedWith = await _pumpAmount(tester, database, food: dates);
      await tester.enterText(find.byType(TextField), '237.5');

      await tester.tap(find.byTooltip(english.changeFoodTooltip));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('calories')), '200');
      await tester.tap(find.text(english.save));
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      database.gate.complete();
      await tester.pumpAndSettle();

      expect(find.text(english.caloriesPer100g('200')), findsOne);
      expect(find.text('475'), findsOne);
      await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
      await tester.pumpAndSettle();
      expect(closedWith, [true]);
      final entry = await database
          .select(database.foodLogEntryTable)
          .getSingle();
      expect(
        [entry.grams, entry.per100g.calories, entry.totals.calories],
        [2375, 2000, 4750],
      );
    });

    testWidgets("a food the server sent, not on the phone yet, changes under "
        'its ID, and the typed grams stay', (tester) async {
      final database = _memoryDatabase();
      final sent = Food(
        id: 'sent-dates',
        nameAr: null,
        nameEn: 'Date maamoul',
        per100g: const Nutrients(
          calories: 4420,
          protein: 56,
          carbs: 640,
          fat: 182,
        ),
        own: true,
        revision: 1,
        sentRevision: 1,
      );
      final closedWith = await _pumpAmount(tester, database, food: sent);
      await tester.enterText(find.byType(TextField), '237.5');

      await tester.tap(find.byTooltip(english.changeFoodTooltip));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('calories')), '200');
      await tester.tap(find.text(english.save));
      await tester.pumpAndSettle();

      final stored = await database.select(database.foodTable).getSingle();
      expect(
        [stored.id, stored.revision, stored.per100g.calories],
        ['sent-dates', 2, 2000],
      );
      expect(find.text('237.5'), findsOne);
      expect(find.text('475'), findsOne);
      await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
      await tester.pumpAndSettle();
      expect(closedWith, [true]);
      final entry = await database
          .select(database.foodLogEntryTable)
          .getSingle();
      expect(
        [entry.grams, entry.per100g.calories, entry.totals.calories],
        [2375, 2000, 4750],
      );
    });

    testWidgets('deleted by a pull while open, Log closes the screen and '
        'logs nothing', (tester) async {
      final database = _memoryDatabase();
      final dates = await addDates(database);
      final closedWith = await _pumpAmount(tester, database, food: dates);

      await database.storeFood(
        Food(
          id: dates.id,
          nameAr: dates.nameAr,
          nameEn: dates.nameEn,
          per100g: dates.per100g,
          own: true,
          revision: 2,
          sentRevision: 2,
          deleted: true,
        ),
      );
      await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
      await tester.pumpAndSettle();

      expect(closedWith, [null]);
      expect(find.byType(AmountScreen), findsNothing);
      expect(await database.select(database.foodLogEntryTable).get(), isEmpty);
    });

    testWidgets('deleted, the screen closes and logs nothing', (tester) async {
      final database = _memoryDatabase();
      final closedWith = await _pumpAmount(
        tester,
        database,
        food: await addDates(database),
      );

      await tester.tap(find.byTooltip(english.changeFoodTooltip));
      await tester.pumpAndSettle();
      await tester.tap(find.text(english.delete));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(english.delete),
        ),
      );
      await tester.pumpAndSettle();

      expect(closedWith, [null]);
      expect(find.byType(AmountScreen), findsNothing);
      expect(await database.select(database.foodLogEntryTable).get(), isEmpty);
    });
  });

  group('an own food, edit and Log together', () {
    final dates = Food(
      id: 'dates',
      nameAr: null,
      nameEn: 'Date maamoul',
      per100g: const Nutrients(
        calories: 4420,
        protein: 56,
        carbs: 640,
        fat: 182,
      ),
      own: true,
      revision: 1,
      sentRevision: 1,
    );

    testWidgets('two taps on edit while it prepares open one form, and '
        'deleting there closes the step', (tester) async {
      final database = _HeldStoreDatabase();
      addTearDown(database.close);
      final closedWith = await _pumpAmount(tester, database, food: dates);

      database.hold = Completer();
      await tester.tap(find.byTooltip(english.changeFoodTooltip));
      await tester.tap(find.byTooltip(english.changeFoodTooltip));
      database.hold!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(OwnFoodFormScreen), findsOne);

      await tester.tap(find.text(english.delete));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(english.delete),
        ),
      );
      await tester.pumpAndSettle();

      expect(closedWith, [null]);
      expect(find.byType(AmountScreen), findsNothing);
      expect(await database.select(database.foodLogEntryTable).get(), isEmpty);
    });

    testWidgets('an edit tap while Log is pending opens nothing, and Log '
        'finishes', (tester) async {
      final database = _SlowDatabase();
      addTearDown(database.close);
      final closedWith = await _pumpAmount(tester, database, food: dates);

      await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
      await tester.pump();
      await tester.tap(find.byTooltip(english.changeFoodTooltip));
      await tester.pumpAndSettle();
      expect(find.byType(OwnFoodFormScreen), findsNothing);

      database.save.complete();
      await tester.pumpAndSettle();
      expect(closedWith, [true]);
    });
  });

  testWidgets('adds the entry to the chosen meal on the diary day it was '
      'opened for, and closes', (tester) async {
    final database = _memoryDatabase();
    final closedWith = await _pumpAmount(tester, database);

    await tester.tap(find.text('Pre-workout'));
    await tester.pump();
    await tester.tap(find.text(english.logButton('Pre-workout')));
    await tester.pumpAndSettle();

    expect(closedWith, [true]);
    final entry = await database.select(database.foodLogEntryTable).getSingle();
    expect(
      (entry.meal, entry.mealName, entry.grams, entry.diaryDay),
      (Meal.extra, 'Pre-workout', 1500, '2026-11-23'),
    );
  });

  testWidgets('a save that finishes after Back leaves the screen behind open', (
    tester,
  ) async {
    final database = _SlowDatabase();
    addTearDown(database.close);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        theme: lightTheme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<bool>(
                        builder: (_) => AmountScreen(
                          database: database,
                          food: _rice,
                          start: const EntryAmount.grams(1500),
                          diaryDay: '2026-11-23',
                          meal: const DiaryMeal(Meal.lunch),
                          meals: const [DiaryMeal(Meal.lunch)],
                        ),
                      ),
                    ),
                    child: const Text('search'),
                  ),
                ),
              ),
            ),
            child: const Text('diary'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('diary'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('search'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(english.logButton(english.mealName('lunch'))));
    await tester.pump();
    await tester.pageBack();
    await tester.pump(const Duration(milliseconds: 10));
    database.save.complete();
    await tester.pumpAndSettle();

    expect(find.text('search'), findsOneWidget);
  });
}
