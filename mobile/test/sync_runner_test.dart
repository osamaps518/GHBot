import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart'
    show
        ApplyInterceptorConnection,
        DatabaseConnection,
        QueryExecutor,
        QueryInterceptor,
        driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/auth/auth_session.dart';
import 'package:ghbot/core/api_client.dart';
import 'package:ghbot/core/database.dart';
import 'package:ghbot/core/sync_runner.dart';
import 'package:ghbot/food_log/food_log_api.dart';
import 'package:ghbot/food_log/entry.dart';
import 'package:ghbot/food_log/meal.dart';
import 'package:ghbot/foods/food.dart';
import 'package:ghbot/foods/foods_api.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fake_backend.dart';

/// Rice, 150 g, at lunch on 2026-11-23: first example in
/// docs/design/diary.md#worked-examples,
/// as the server stores it.
Map<String, Object?> _rice150Json(String id) => {
  'id': id,
  'deleted': false,
  'revision': 1,
  'food_id': 'rice',
  'meal': 'lunch',
  'meal_name': null,
  'diary_day': '2026-11-23',
  'grams': 150.0,
  'unit': null,
  'unit_count': null,
  'unit_grams': null,
  'logged_at': '2026-11-23T10:00:00.000Z',
  'per_100g': {'calories': 130.0, 'protein': 2.7, 'carbs': 28.2, 'fat': 0.3},
  'totals': {'calories': 195.0, 'protein': 4.1, 'carbs': 42.3, 'fat': 0.5},
};

/// Milk with cups and a density, as `GET /foods` sends it.
const _milkJson = {
  'id': 'milk',
  'name_ar': 'حليب',
  'name_en': 'Milk',
  'calories': 61.0,
  'protein': 3.3,
  'carbs': 4.8,
  'fat': 3.3,
  'units': {'cup': 245.0},
  'density': 1.031,
  'barcode': null,
  'own': false,
  'deleted': false,
  'revision': 0,
};

void main() {
  late FakeBackend backend;
  late AuthSession session;
  late AppDatabase database;
  late SyncRunner runner;

  /// Alice signed in, her empty database, and a runner for her. A
  /// `testWidgets` test calls this again in its body: calls to the fake
  /// backend made outside fake time never finish inside it.
  Future<void> startAsAlice() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    backend = FakeBackend();
    session = AuthSession(
      ApiClient(client: backend.client, baseUrl: 'http://backend.test'),
    );
    await session.signIn('alice');
    database = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    runner = SyncRunner(
      session: session,
      userId: userIdFor('alice'),
      database: database,
    );
    addTearDown(database.close);
  }

  setUp(startAsAlice);

  /// Logs rice into lunch on 2026-11-23 and returns the entry's ID.
  Future<String> logRice({int grams = 1500}) async {
    await database.logEntry(
      food: Food.fromJson(riceJson),
      meal: const DiaryMeal(Meal.lunch),
      amount: EntryAmount.grams(grams),
      diaryDay: '2026-11-23',
      loggedAt: DateTime.utc(2026, 11, 23, 10),
    );
    return (await database.unsentEntries()).last.id;
  }

  test('a lost answer leaves the entry unsent; the retry marks it sent and '
      'the server keeps one copy', () async {
    final id = await logRice();
    backend.loseAnswers = true;

    await runner.run();

    expect(backend.entries, {id: _rice150Json(id)});
    expect(await database.unsentEntries(), hasLength(1));

    backend.loseAnswers = false;
    await runner.run();

    expect(await database.unsentEntries(), isEmpty);
    expect(backend.entries, {id: _rice150Json(id)});
    expect(backend.entryRequests, hasLength(2));
  });

  group('an entry in a unit', () {
    Future<String> logMilk(EntryAmount amount) async {
      backend.foods = [...backend.foods, _milkJson];
      await database.logEntry(
        food: Food.fromJson(_milkJson),
        meal: const DiaryMeal(Meal.lunch),
        amount: amount,
        diaryDay: '2026-11-23',
        loggedAt: DateTime.utc(2026, 11, 23, 10),
      );
      return (await database.unsentEntries()).last.id;
    }

    test('is sent with its unit, count and grams per unit as plain numbers, '
        'and an entry in grams with nulls', () async {
      final cups = await logMilk(EntryAmount.unit('cup', 200, 245000));
      final ml = await logMilk(EntryAmount.unit(mlUnit, 25000, 1031));
      final grams = await logMilk(const EntryAmount.grams(1000));

      await runner.run();

      Map<String, Object?> sentUnit(String id) => {
        for (final key in ['grams', 'unit', 'unit_count', 'unit_grams'])
          key: backend.entries[id]![key],
      };
      expect(sentUnit(cups), {
        'grams': 490.0,
        'unit': 'cup',
        'unit_count': 2.0,
        'unit_grams': 245.0,
      });
      expect(sentUnit(ml), {
        'grams': 257.8,
        'unit': 'ml',
        'unit_count': 250.0,
        'unit_grams': 1.031,
      });
      expect(sentUnit(grams), {
        'grams': 100.0,
        'unit': null,
        'unit_count': null,
        'unit_grams': null,
      });
    });

    test("a pulled copy replaces the phone's unit, and one in grams clears "
        'it', () async {
      final id = await logMilk(EntryAmount.unit('cup', 200, 245000));
      await runner.run();
      backend.storeEntry('alice', {
        ...backend.entries[id]!,
        'revision': 2,
        'unit_count': 3.0,
        'grams': 735.0,
        'totals': {
          'calories': 448.4,
          'protein': 24.3,
          'carbs': 35.3,
          'fat': 24.3,
        },
      });
      await runner.run();

      Future<List<Object?>> stored() async {
        final entry =
            (await database.watchDiaryDay('2026-11-23').first).single.entry;
        return [entry.grams, entry.unit, entry.unitCount, entry.unitGrams];
      }

      expect(await stored(), [7350, 'cup', 300, 245000]);

      backend.storeEntry('alice', {
        ...backend.entries[id]!,
        'revision': 3,
        'unit': null,
        'unit_count': null,
        'unit_grams': null,
        'grams': 100.0,
        'totals': {'calories': 61.0, 'protein': 3.3, 'carbs': 4.8, 'fat': 3.3},
      });
      await runner.run();

      expect(await stored(), [1000, null, null, null]);
    });
  });

  test('offline, nothing is sent; online, the entry is', () async {
    final id = await logRice();
    backend.offline = true;

    await runner.run();

    expect(backend.entries, isEmpty);
    expect(await database.unsentEntries(), hasLength(1));

    backend.offline = false;
    await runner.run();

    expect(backend.entries, {id: _rice150Json(id)});
    expect(await database.unsentEntries(), isEmpty);
  });

  test('an edit made while the entry is being sent is sent next', () async {
    final id = await logRice();
    backend.holdSave = Completer();
    final sending = runner.run();
    await pumpEventQueue();

    await database.changeAmount(id, const EntryAmount.grams(2000));
    backend.holdSave!.complete();
    await sending;

    expect(await database.unsentEntries(), hasLength(1));
    await runner.run();
    expect(backend.entries[id], containsPair('grams', 200.0));
    expect(backend.entries[id], containsPair('revision', 2));
    expect(await database.unsentEntries(), isEmpty);
  });

  /// Answers every entry call with [status] and [body].
  void answerEntries(int status, [Object? body = const {'detail': 'No'}]) {
    backend.intercept = (request) =>
        request.url.path.startsWith('/me/food-log/entries/')
        ? http.Response(jsonEncode(body), status)
        : null;
  }

  /// A body for a 422 or 409 answer.
  const refusal = {
    'detail': [
      {'type': 'value_error'},
    ],
  };

  for (final status in [422, 409]) {
    test('a $status for a revision changed since it was sent leaves the new '
        'revision unrefused, and it is sent next', () async {
      final id = await logRice();
      answerEntries(status, refusal);
      backend.holdSave = Completer();
      final sending = runner.run();
      await pumpEventQueue();

      await database.changeAmount(id, const EntryAmount.grams(2000));
      backend.holdSave!.complete();
      await sending;

      final entry = (await database.unsentEntries()).single;
      expect(entry.revision, 2);
      expect(entry.refused, isFalse);

      backend.intercept = null;
      await runner.run();

      expect(backend.entries[id], containsPair('revision', 2));
      expect(await database.unsentEntries(), isEmpty);
    });

    test('a $status refuses the entry: it is marked and not sent again '
        'until it changes', () async {
      final id = await logRice();
      answerEntries(status, refusal);

      await runner.run();
      await runner.run();

      expect(backend.entryRequests, hasLength(1));
      final entry =
          (await database.watchDiaryDay('2026-11-23').first).single.entry;
      expect(entry.refused, isTrue);
      expect(await database.unsentEntries(), isEmpty);

      backend.intercept = null;
      await database.changeAmount(id, const EntryAmount.grams(2000));
      await runner.run();

      expect(backend.entries[id], containsPair('grams', 200.0));
      expect(await database.unsentEntries(), isEmpty);
    });
  }

  test('a moved entry is sent with its new day and nothing else changed, '
      'even after a refusal', () async {
    final id = await logRice();
    answerEntries(422, refusal);
    await runner.run();
    backend.intercept = null;

    await database.moveEntry(id, '2026-11-21');
    await runner.run();

    expect(backend.entries[id], {
      ..._rice150Json(id),
      'diary_day': '2026-11-21',
      'revision': 2,
    });
    expect(await database.unsentEntries(), isEmpty);
  });

  for (final (failure, status, body) in [
    ('a server error', 500, {'detail': 'Internal Server Error'}),
    ('a sign-in failure', 401, {'detail': 'Not authenticated'}),
    ('an unexpected answer', 200, ['not', 'an', 'entry']),
  ]) {
    test('$failure is tried again', () async {
      await logRice();
      answerEntries(status, body);

      await runner.run();
      await runner.run();

      expect(backend.entryRequests, hasLength(status == 401 ? 4 : 2));
      expect(await database.unsentEntries(), hasLength(1));
    });
  }

  test('an entry deleted before it was ever sent is still deleted on the '
      'server, since its first send may have arrived', () async {
    final id = await logRice();
    await database.deleteEntry(id);

    await runner.run();

    expect(backend.entryRequests.single.method, 'DELETE');
    expect(backend.entries[id], containsPair('deleted', true));
    expect(await database.unsentEntries(), isEmpty);
  });

  for (final status in [409, 422]) {
    test('a delete refused with $status leaves the phone and is not sent '
        "again; another user's row stays as it was", () async {
      final id = await logRice();
      if (status == 409) {
        final bob = AuthSession(
          ApiClient(client: backend.client, baseUrl: 'http://backend.test'),
        );
        await bob.signIn('bob');
        await bob.put(
          '/me/food-log/entries/$id',
          _rice150Json(id),
          (json) => json,
        );
      } else {
        answerEntries(status, refusal);
      }
      await database.deleteEntry(id);

      await runner.run();
      await runner.run();

      expect(
        backend.entryRequests.where((request) => request.method == 'DELETE'),
        hasLength(1),
      );
      expect(await database.select(database.foodLogEntryTable).get(), isEmpty);
      if (status == 409) expect(backend.entries[id], _rice150Json(id));
    });
  }

  test('a sent entry that is deleted is deleted on the server', () async {
    final id = await logRice();
    await runner.run();
    await database.deleteEntry(id);

    await runner.run();

    expect(backend.entries[id], containsPair('deleted', true));
    expect(await database.unsentEntries(), isEmpty);
  });

  test(
    "one user's entries are never sent with another user's sign-in",
    () async {
      final first = await logRice();
      await logRice(grams: 2000);
      backend.holdSave = Completer();
      final sending = runner.run();
      await pumpEventQueue();

      await session.signIn('bob');
      backend.holdSave!.complete();
      await sending;
      await runner.run();

      expect(backend.entryRequests, hasLength(1));
      expect(backend.entries.keys, [first]);
      expect(backend.requestsTo('GET', '/me/food-log/changes'), isEmpty);
    },
  );

  for (final deleted in [false, true]) {
    test('a ${deleted ? 'DELETE' : 'PUT'} whose token expires while another '
        "user signs in is not sent again with that user's token", () async {
      final id = await logRice();
      if (deleted) await database.deleteEntry(id);
      backend.holdSave = Completer();
      final sending = runner.run();
      await pumpEventQueue();

      backend.expireTokens();
      await session.signIn('bob');
      backend.holdSave!.complete();
      await sending;

      expect(backend.entryRequests, hasLength(1));
      expect(
        backend.entryRequests.single.headers['authorization'],
        startsWith('Bearer token-alice-'),
      );
      expect(backend.entries, isEmpty);
      expect(await database.unsentEntries(), hasLength(1));
    });
  }

  test('one run at a time: runs asked for during a run make one more run '
      'after it', () async {
    final id = await logRice();
    backend.holdSave = Completer();
    final first = runner.run();
    await pumpEventQueue();

    await database.changeAmount(id, const EntryAmount.grams(2000));
    final second = runner.run();
    final third = runner.run();
    await pumpEventQueue();
    expect(backend.entryRequests, hasLength(1));

    backend.holdSave!.complete();
    await Future.wait([first, second, third]);
    expect(backend.entryRequests, hasLength(2));
    expect(backend.entries[id], containsPair('revision', 2));
  });

  testWidgets('after a failed run it tries again in 30 s, doubling up to '
      '5 min, and starts over after a run that succeeds', (tester) async {
    Future<void> expectTriesAfter(int seconds, int tries) async {
      await tester.pump(Duration(seconds: seconds));
      expect(backend.entryRequests, hasLength(tries));
    }

    await database.close();
    await startAsAlice();
    await logRice();
    backend.offline = true;
    await runner.run();
    expect(backend.entryRequests, hasLength(1));

    await expectTriesAfter(29, 1);
    await expectTriesAfter(1, 2);
    await expectTriesAfter(59, 2);
    await expectTriesAfter(1, 3);
    await expectTriesAfter(120, 4);
    await expectTriesAfter(240, 5);
    await expectTriesAfter(299, 5);
    await expectTriesAfter(1, 6);
    await expectTriesAfter(300, 7);

    backend.offline = false;
    await expectTriesAfter(300, 8);
    expect(await database.unsentEntries(), isEmpty);
    await expectTriesAfter(600, 8);

    await logRice();
    backend.offline = true;
    await runner.run();
    await expectTriesAfter(30, 10);

    await runner.close();
  });

  group('when the server kept another copy', () {
    test('the phone takes it', () async {
      final id = await logRice();
      backend.entries[id] = {
        ..._rice150Json(id),
        'revision': 3,
        'grams': 200.0,
        'totals': {
          'calories': 260.0,
          'protein': 5.4,
          'carbs': 56.4,
          'fat': 0.6,
        },
      };

      await runner.run();

      final entry =
          (await database.watchDiaryDay('2026-11-23').first).single.entry;
      expect(entry.grams, 2000);
      expect(entry.totals.calories, 2600);
      expect(entry.revision, 3);
      expect(await database.unsentEntries(), isEmpty);
    });

    test('a copy the server deleted leaves the phone too', () async {
      final id = await logRice();
      backend.entries[id] = {..._rice150Json(id), 'deleted': true};

      await runner.run();

      expect(await database.watchDiaryDay('2026-11-23').first, isEmpty);
      expect(await database.unsentEntries(), isEmpty);
    });

    test('the phone keeps its own if it changed since it was sent', () async {
      final id = await logRice();
      backend.entries[id] = {..._rice150Json(id), 'revision': 3};
      backend.holdSave = Completer();
      final sending = runner.run();
      await pumpEventQueue();

      await database.changeAmount(id, const EntryAmount.grams(2000));
      backend.holdSave!.complete();
      await sending;

      final entry =
          (await database.watchDiaryDay('2026-11-23').first).single.entry;
      expect(entry.grams, 2000);
      expect(entry.unsent, isTrue);
    });
  });

  group('pulling', () {
    /// The pulls the runner made.
    Iterable<http.Request> pulls() =>
        backend.requestsTo('GET', '/me/food-log/changes');

    test("a run brings down the server's entries and their foods; the next "
        'one sends back the marker it got', () async {
      backend.storeEntry('alice', _rice150Json('from-another-phone'));

      await runner.run();

      final logged = (await database.watchDiaryDay('2026-11-23').first).single;
      expect(logged.entry.id, 'from-another-phone');
      expect(logged.entry.totals.calories, 1950);
      expect(logged.entry.unsent, isFalse);
      expect(logged.food.name('en'), 'Cooked white rice');
      expect(pulls().single.url.query, isEmpty);

      // The stand-in refuses a marker it didn't give, and its markers have
      // a `+`, which a hand-built query would turn into a space.
      backend.storeEntry('alice', _rice150Json('later'));
      await runner.run();

      expect(pulls().last.url.queryParameters['since'], contains('+'));
      expect(await database.watchDiaryDay('2026-11-23').first, hasLength(2));
    });

    test('a run sends first, then pulls; after a failed send, the pull '
        'waits for the next run', () async {
      await logRice();
      answerEntries(500, {'detail': 'Internal Server Error'});

      await runner.run();
      expect(pulls(), isEmpty);

      backend.intercept = null;
      await runner.run();

      expect(backend.requests.reversed.take(2).map((r) => r.method), [
        'GET',
        'PUT',
      ]);
    });

    /// Sends a logged entry, then holds the next run's pull while [change]
    /// runs on the phone, and answers it with the server's copy as
    /// [serverCopy] makes it. Returns the entry's ID.
    Future<String> changeDuringPull(
      Map<String, Object?> Function(String id) serverCopy,
      Future<void> Function(String id) change,
    ) async {
      final id = await logRice();
      await runner.run();
      backend
        ..storeEntry('alice', serverCopy(id))
        ..holdPull = Completer();
      final pulling = runner.run();
      await pumpEventQueue();

      await change(id);
      backend.holdPull!.complete();
      await pulling;
      return id;
    }

    test("a pull doesn't overwrite a change the phone hasn't sent", () async {
      await changeDuringPull(
        (id) => {..._rice150Json(id), 'revision': 3, 'grams': 200.0},
        (id) => database.changeAmount(id, const EntryAmount.grams(2500)),
      );

      final entry =
          (await database.watchDiaryDay('2026-11-23').first).single.entry;
      expect(entry.grams, 2500);
      expect(entry.unsent, isTrue);
    });

    test("a pull doesn't overwrite a refused entry", () async {
      final id = await logRice();
      answerEntries(422, refusal);
      await runner.run();
      backend
        ..intercept = null
        ..storeEntry('alice', {
          ..._rice150Json(id),
          'revision': 2,
          'grams': 200.0,
        });

      await runner.run();

      final entry =
          (await database.watchDiaryDay('2026-11-23').first).single.entry;
      expect(entry.grams, 1500);
      expect(entry.refused, isTrue);
    });

    test("a pull doesn't bring back an entry deleted on the phone, and the "
        'delete is sent next', () async {
      final id = await changeDuringPull(_rice150Json, database.deleteEntry);

      expect(await database.watchDiaryDay('2026-11-23').first, isEmpty);
      await runner.run();
      expect(backend.entries[id], containsPair('deleted', true));
    });

    test('an entry the server deleted leaves the phone, even with a change '
        'not sent yet', () async {
      await changeDuringPull(
        (id) => {..._rice150Json(id), 'deleted': true},
        (id) => database.changeAmount(id, const EntryAmount.grams(2500)),
      );

      expect(await database.select(database.foodLogEntryTable).get(), isEmpty);
    });

    test("a pulled change replaces the phone's confirmed copy", () async {
      final id = await logRice();
      await runner.run();
      backend.storeEntry('alice', {
        ..._rice150Json(id),
        'revision': 2,
        'grams': 200.0,
        'totals': {
          'calories': 260.0,
          'protein': 5.4,
          'carbs': 56.4,
          'fat': 0.6,
        },
      });

      await runner.run();

      final entry =
          (await database.watchDiaryDay('2026-11-23').first).single.entry;
      expect(entry.id, id);
      expect(entry.grams, 2000);
      expect(entry.totals.calories, 2600);
      expect(entry.totals.protein, 54);
      expect(entry.revision, 2);
      expect(entry.sentRevision, 2);
      expect(await database.unsentEntries(), isEmpty);
    });

    test('a fixed catalog food replaces the copy on the phone; entries keep '
        'the values they were logged with', () async {
      await logRice();
      await runner.run();
      backend.changeFood({...riceJson, 'calories': 140.0});

      await runner.run();

      final logged = (await database.watchDiaryDay('2026-11-23').first).single;
      expect(logged.food.per100g.calories, 1400);
      expect(logged.entry.per100g.calories, 1300);
      expect(logged.entry.totals.calories, 1950);
    });

    test('a pulled food keeps its units and density on the phone', () async {
      await logRice();
      await runner.run();
      backend.changeFood({
        ...riceJson,
        'units': {'cup': 158.0, 'piece': 12.0},
        'density': 1.031,
      });

      await runner.run();

      final food =
          (await database.watchDiaryDay('2026-11-23').first).single.food;
      expect(food.orderedUnits, [('piece', 12000), ('cup', 158000)]);
      expect(food.density, 1031);
    });

    test('an entry pulled with a food the phone lacks shows in the diary, '
        "though the food didn't change", () async {
      await logRice();
      await runner.run();
      backend.storeEntry('alice', {
        ..._rice150Json('from-another-phone'),
        'food_id': 'oil',
        'grams': 10.0,
        'per_100g': {
          'calories': 884.0,
          'protein': 0.0,
          'carbs': 0.0,
          'fat': 100.0,
        },
        'totals': {'calories': 88.4, 'protein': 0.0, 'carbs': 0.0, 'fat': 10.0},
      });

      await runner.run();

      final diary = await database.watchDiaryDay('2026-11-23').first;
      expect(diary.map((logged) => logged.food.name('en')), [
        'Cooked white rice',
        'Olive oil',
      ]);
    });

    test('a pull whose answer is lost keeps the old marker, and the next one '
        'asks again from it', () async {
      await runner.run();
      backend
        ..storeEntry('alice', _rice150Json('later'))
        ..loseAnswers = true;

      await runner.run();
      backend.loseAnswers = false;
      await runner.run();

      final [_, lost, again] = pulls().toList();
      expect(again.url.query, isNotEmpty);
      expect(again.url.query, lost.url.query);
      expect(await database.watchDiaryDay('2026-11-23').first, hasLength(1));
    });

    test('a pull whose storing fails stores none of it and keeps the old '
        'marker, and the next one asks again from it', () async {
      final id = await logRice();
      await runner.run();
      final oldMarker =
          (await database.select(database.pullMarkerTable).getSingle()).marker;
      backend
        ..changeFood({...riceJson, 'calories': 140.0})
        ..storeEntry('alice', _rice150Json('later'));
      // Fails the pull's last write: by then the food and the entry are
      // written and the old marker deleted.
      await database.customStatement(
        'CREATE TRIGGER fail_marker BEFORE INSERT ON pull_marker '
        "BEGIN SELECT RAISE(ABORT, 'disk full'); END",
      );

      await expectLater(runner.run(), throwsA(isA<SqliteException>()));

      final logged = (await database.watchDiaryDay('2026-11-23').first).single;
      expect(logged.entry.id, id);
      expect(logged.food.per100g.calories, 1300);
      expect(
        (await database.select(database.pullMarkerTable).getSingle()).marker,
        oldMarker,
      );

      await database.customStatement('DROP TRIGGER fail_marker');
      await runner.run();

      expect(pulls().last.url.queryParameters['since'], oldMarker);
      final diary = await database.watchDiaryDay('2026-11-23').first;
      expect(
        diary.map((logged) => logged.entry.id),
        unorderedEquals([id, 'later']),
      );
      expect(diary.first.food.per100g.calories, 1400);
      expect(
        (await database.select(database.pullMarkerTable).getSingle()).marker,
        isNot(oldMarker),
      );
    });

    test(
      "a pull answered after another user's sign-in stores nothing",
      () async {
        backend
          ..storeEntry('alice', _rice150Json('from-another-phone'))
          ..holdPull = Completer();
        final pulling = runner.run();
        await pumpEventQueue();

        await session.signIn('bob');
        backend.holdPull!.complete();
        await pulling;

        expect(await database.watchDiaryDay('2026-11-23').first, isEmpty);
        expect(await database.select(database.pullMarkerTable).get(), isEmpty);
      },
    );

    test("a pull isn't sent when another user signs in while the phone reads "
        'its marker', () async {
      await database.close();
      final markerRead = _HoldMarkerRead();
      database = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ).interceptWith(markerRead),
      );
      addTearDown(database.close);
      runner = SyncRunner(
        session: session,
        userId: userIdFor('alice'),
        database: database,
      );
      final pulling = runner.run();
      await markerRead.started.future;

      await session.signIn('bob');
      markerRead.release.complete();
      await pulling;

      expect(pulls(), isEmpty);
    });

    test("a phone whose change lost to another phone's at the same revision "
        "takes the server's copy, and keeps it", () async {
      // Two phones means two databases at once, which Drift warns about.
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final id = await logRice();
      await runner.run();
      final otherSession = AuthSession(
        ApiClient(client: backend.client, baseUrl: 'http://backend.test'),
      );
      await otherSession.signIn('alice');
      final otherDatabase = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      addTearDown(otherDatabase.close);
      final otherRunner = SyncRunner(
        session: otherSession,
        userId: userIdFor('alice'),
        database: otherDatabase,
      );
      await otherRunner.run();

      await database.changeAmount(id, const EntryAmount.grams(2000));
      await otherDatabase.changeAmount(id, const EntryAmount.grams(2500));
      await runner.run();
      await otherRunner.run();

      Future<void> expectServerCopy() async {
        final entry = (await otherDatabase.watchDiaryDay('2026-11-23').first)
            .single
            .entry;
        expect(entry.grams, 2000);
        expect(entry.totals.calories, 2600);
        expect(entry.revision, 2);
        expect(entry.sentRevision, 2);
        expect(await otherDatabase.unsentEntries(), isEmpty);
      }

      await expectServerCopy();
      await otherRunner.run();
      await expectServerCopy();
    });

    testWidgets('the rows each pull brings again start no more runs', (
      tester,
    ) async {
      await database.close();
      await startAsAlice();
      runner.start();
      await logRice();
      await tester.pump(const Duration(seconds: 10));
      final settled = pulls().length;

      // Like the server inside its 30-second margin, the stand-in sends the
      // last change again with every pull. Writing it would start the 2 s
      // timer, and so another pull, again and again.
      await tester.pump(const Duration(minutes: 1));

      expect(pulls(), hasLength(settled));
      expect(backend.entries, hasLength(1));
      await runner.close();
    });
  });

  group('own foods', () {
    /// Adds date maamoul, from the mockups, as an own food and returns it.
    Future<Food> addMaamoul() => database.addOwnFood(
      nameAr: 'معمول بالتمر',
      nameEn: null,
      per100g: const Nutrients(
        calories: 4420,
        protein: 56,
        carbs: 640,
        fat: 182,
      ),
      barcode: '6251003451205',
    );

    /// Date maamoul as the server stores it.
    Map<String, Object?> maamoulJson(String id) => {
      'id': id,
      'revision': 1,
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
    };

    Future<Food> changeMaamoul(Food food) => database.changeOwnFood(
      food,
      nameAr: 'معمول بالجوز',
      nameEn: null,
      per100g: food.per100g,
      barcode: food.barcode,
    );

    /// Answers every own food call with [status] and [body].
    void answerOwnFoods(int status, Object? body) {
      backend.intercept = (request) => request.url.path.startsWith('/me/foods/')
          ? http.Response(
              jsonEncode(body),
              status,
              headers: {'content-type': 'application/json; charset=utf-8'},
            )
          : null;
    }

    test('a new own food is sent, and marked sent once the server keeps '
        'it', () async {
      final food = await addMaamoul();

      await runner.run();

      expect(backend.ownFoods, {food.id: maamoulJson(food.id)});
      expect(await database.unsentOwnFoods(), isEmpty);
    });

    test('a lost answer leaves the own food unsent; the retry marks it '
        'sent', () async {
      final food = await addMaamoul();
      backend.loseAnswers = true;

      await runner.run();

      expect(await database.unsentOwnFoods(), hasLength(1));

      backend.loseAnswers = false;
      await runner.run();

      expect(await database.unsentOwnFoods(), isEmpty);
      expect(backend.ownFoods, {food.id: maamoulJson(food.id)});
      expect(backend.ownFoodRequests, hasLength(2));
    });

    for (final status in [422, 409]) {
      test('a $status refuses the own food: it is marked and not sent '
          'again', () async {
        final food = await addMaamoul();
        answerOwnFoods(status, refusal);

        await runner.run();
        await runner.run();

        expect(backend.ownFoodRequests, hasLength(1));
        expect(await database.unsentOwnFoods(), isEmpty);
        final stored = (await database.searchStoredFoods('معمول')).single;
        expect([stored.id, stored.refused], [food.id, isTrue]);
      });
    }

    test('a server error is tried again', () async {
      await addMaamoul();
      answerOwnFoods(500, {'detail': 'Internal Server Error'});

      await runner.run();
      await runner.run();

      expect(backend.ownFoodRequests, hasLength(2));
      expect(await database.unsentOwnFoods(), hasLength(1));
    });

    /// The phone's only food.
    Future<Food> storedFood() async =>
        (await database.select(database.foodTable).get()).single;

    for (final status in [200, 201]) {
      test("a $status with another copy at the revision sent: the phone takes "
          'the copy the server kept, confirmed', () async {
        final food = await addMaamoul();
        answerOwnFoods(status, {
          ...maamoulJson(food.id),
          'name_ar': 'معمول',
          'name_en': 'Maamoul',
          'calories': 450.0,
          'barcode': '12345678',
        });

        await FoodsApi(session).send(database, food);

        final stored = await storedFood();
        expect(
          [stored.nameAr, stored.nameEn, stored.per100g.calories],
          ['معمول', 'Maamoul', 4500],
        );
        expect(
          [
            stored.barcode,
            stored.revision,
            stored.sentRevision,
            stored.refused,
          ],
          ['12345678', 1, 1, false],
        );
      });
    }

    for (final (status, body, sent) in [
      (201, null, 1),
      (422, refusal, 0),
      (409, refusal, 0),
    ]) {
      test('a $status for a revision changed since it was sent leaves the new '
          'revision as it is, unsent and not refused, and a 201 confirms '
          'the revision sent', () async {
        final food = await addMaamoul();
        answerOwnFoods(status, body ?? maamoulJson(food.id));
        backend.holdSave = Completer();
        final sending = FoodsApi(session).send(database, food);
        await pumpEventQueue();

        await changeMaamoul(food);
        backend.holdSave!.complete();
        await sending;

        final stored = await storedFood();
        expect(
          [stored.nameAr, stored.revision, stored.sentRevision, stored.refused],
          ['معمول بالجوز', 2, sent, false],
        );
        expect(await database.unsentOwnFoods(), hasLength(1));
      });
    }

    testWidgets('a saved own food is sent 2 s later, without an entry; the '
        'pulls that bring it again start no more runs', (tester) async {
      await database.close();
      await startAsAlice();
      runner.start();
      await tester.pump(const Duration(seconds: 10));
      Iterable<http.Request> pulls() =>
          backend.requestsTo('GET', '/me/food-log/changes');

      final food = await addMaamoul();
      await tester.pump(const Duration(seconds: 3));

      expect(backend.ownFoods, {food.id: maamoulJson(food.id)});
      expect(await database.unsentOwnFoods(), isEmpty);
      final settled = pulls().length;

      // The stand-in sends the own food again with every pull, as the
      // server does inside its 30-second margin.
      await tester.pump(const Duration(minutes: 1));

      expect(pulls(), hasLength(settled));
      expect(backend.ownFoodRequests, hasLength(1));
      await runner.close();
    });

    test('a new install pulls the own foods, logged or not', () async {
      final food = await addMaamoul();
      await runner.run();
      final reinstalled = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      addTearDown(reinstalled.close);

      await SyncRunner(
        session: session,
        userId: userIdFor('alice'),
        database: reinstalled,
      ).run();

      final pulled = (await reinstalled.searchStoredFoods('معمول')).single;
      expect(
        [pulled.id, pulled.own, pulled.barcode, pulled.per100g.fat],
        [food.id, true, '6251003451205', 182],
      );
      expect(await reinstalled.unsentOwnFoods(), isEmpty);
    });

    /// Logs 50 g of [food] into lunch on 2026-11-23 and returns the entry's
    /// ID.
    Future<String> logFood(Food food) async {
      await database.logEntry(
        food: food,
        meal: const DiaryMeal(Meal.lunch),
        amount: const EntryAmount.grams(500),
        diaryDay: '2026-11-23',
        loggedAt: DateTime.utc(2026, 11, 23, 10),
      );
      return (await database.unsentEntries()).last.id;
    }

    test('a new own food and its entry, made offline, both arrive in one '
        'run', () async {
      backend.offline = true;
      final food = await addMaamoul();
      final id = await logFood(food);
      await runner.run();
      expect(backend.ownFoods, isEmpty);
      expect(backend.entries, isEmpty);

      backend.offline = false;
      await runner.run();

      expect(backend.ownFoods, {food.id: maamoulJson(food.id)});
      expect(backend.entries[id], containsPair('food_id', food.id));
      expect(backend.entries[id], containsPair('grams', 50.0));
      expect(await database.unsentOwnFoods(), isEmpty);
      expect(await database.unsentEntries(), isEmpty);
    });

    test('an entry of a refused own food waits, and still counts as '
        'waiting to sync', () async {
      final food = await addMaamoul();
      await logFood(food);
      answerOwnFoods(422, refusal);

      await runner.run();
      await runner.run();

      expect(backend.entryRequests, isEmpty);
      expect(await database.watchUnsentCount().first, 1);
    });

    test("a deleted entry of a refused own food is deleted on the server: "
        "the delete doesn't need the food", () async {
      final food = await addMaamoul();
      final id = await logFood(food);
      answerOwnFoods(422, refusal);
      await runner.run();

      await database.deleteEntry(id);
      await runner.run();

      expect(backend.entryRequests.single.method, 'DELETE');
      expect(await database.select(database.foodLogEntryTable).get(), isEmpty);
    });

    /// The own food calls and the diary and pull calls of the run, as
    /// `METHOD /path`.
    List<String> calls() => [
      for (final request in backend.requests)
        if (!['/dev/token', '/me'].contains(request.url.path))
          '${request.method} ${request.url.path}',
    ];

    /// Deletes [food] on the server from "another phone".
    Future<void> deleteElsewhere(Food food) =>
        session.deleteWithoutAnswer('/me/foods/${food.id}');

    test('a change is sent as a PUT at the new revision, and marked '
        'sent', () async {
      final food = await addMaamoul();
      await runner.run();

      await changeMaamoul(food);
      await runner.run();

      expect(backend.ownFoods[food.id], {
        ...maamoulJson(food.id),
        'revision': 2,
        'name_ar': 'معمول بالجوز',
      });
      expect(await database.unsentOwnFoods(), isEmpty);
    });

    test('a run sends the food changes, then the entries, then the food '
        'deletes, then pulls', () async {
      final changing = await addMaamoul();
      final deleting = await database.addOwnFood(
        nameAr: null,
        nameEn: 'Hummus',
        per100g: Nutrients.zero,
        barcode: null,
      );
      await runner.run();
      backend.requests.clear();

      await changeMaamoul(changing);
      final entryId = await logRice();
      await database.deleteOwnFood(deleting.id);
      await runner.run();

      expect(calls(), [
        'PUT /me/foods/${changing.id}',
        'PUT /me/food-log/entries/$entryId',
        'DELETE /me/foods/${deleting.id}',
        'GET /me/food-log/changes',
      ]);
    });

    test('an edit still queued for a food deleted while another food is '
        'being sent is not sent: the delete wins', () async {
      final foods = [
        await addMaamoul(),
        await database.addOwnFood(
          nameAr: null,
          nameEn: 'Hummus',
          per100g: Nutrients.zero,
          barcode: null,
        ),
      ]..sort((a, b) => a.id.compareTo(b.id));
      final [first, second] = foods;
      await runner.run();
      for (final food in foods) {
        await database.changeOwnFood(
          food,
          nameAr: null,
          nameEn: 'Changed ${food.id}',
          per100g: food.per100g,
          barcode: null,
        );
      }
      backend.requests.clear();
      backend.holdSave = Completer();
      final running = runner.run();
      await pumpEventQueue();

      await database.deleteOwnFood(second.id);
      backend.holdSave!.complete();
      await running;

      expect(calls(), [
        'PUT /me/foods/${first.id}',
        'DELETE /me/foods/${second.id}',
        'GET /me/food-log/changes',
      ]);
      expect(
        backend.ownFoods[second.id],
        containsPair('name_en', second.nameEn),
      );
      expect(backend.ownFoods[second.id], containsPair('deleted', true));
    });

    test('logging from the copy addOwnFood returned, after sync confirmed '
        'the food, keeps it confirmed: a later change and delete send only '
        'the delete', () async {
      final copy = await addMaamoul();
      await runner.run();
      final entryId = await logFood(copy);
      final stored = await database.select(database.foodTable).getSingle();
      await changeMaamoul(stored);
      await database.deleteOwnFood(copy.id);
      backend.requests.clear();

      await runner.run();

      expect(calls(), [
        'PUT /me/food-log/entries/$entryId',
        'DELETE /me/foods/${copy.id}',
        'GET /me/food-log/changes',
      ]);
      expect(
        backend.ownFoods[copy.id],
        containsPair('name_ar', 'معمول بالتمر'),
      );
      expect(backend.entries[entryId], containsPair('food_id', copy.id));
      expect(await database.unsentEntries(), isEmpty);
    });

    test('a food changed and deleted while its first send is in flight is '
        'confirmed at the revision sent: the same run sends its entry and '
        'the delete, and the server keeps the first values', () async {
      final food = await addMaamoul();
      final entryId = await logFood(food);
      backend.holdSave = Completer();
      final running = runner.run();
      await pumpEventQueue();

      await changeMaamoul(food);
      await database.deleteOwnFood(food.id);
      backend.holdSave!.complete();
      await running;

      expect(calls(), [
        'PUT /me/foods/${food.id}',
        'PUT /me/food-log/entries/$entryId',
        'DELETE /me/foods/${food.id}',
        'GET /me/food-log/changes',
      ]);
      expect(
        backend.ownFoods[food.id],
        containsPair('name_ar', 'معمول بالتمر'),
      );
      expect(await database.unsentEntries(), isEmpty);
    });

    test('a food changed while its first send is in flight and deleted '
        'after the answer sends no change: the next run skips it', () async {
      final food = await addMaamoul();
      final entryId = await logFood(food);
      backend.holdSave = Completer();
      final running = runner.run();
      await pumpEventQueue();
      await changeMaamoul(food);
      backend.holdSave!.complete();
      await running;
      await database.deleteOwnFood(food.id);
      backend.requests.clear();

      await runner.run();

      expect(calls(), [
        'PUT /me/food-log/entries/$entryId',
        'DELETE /me/foods/${food.id}',
        'GET /me/food-log/changes',
      ]);
      expect(
        backend.ownFoods[food.id],
        containsPair('name_ar', 'معمول بالتمر'),
      );
    });

    test('a change answered with the food deleted on the server stores the '
        'delete even when the food changed again meanwhile, and a failed '
        'pull leaves it deleted', () async {
      final food = await addMaamoul();
      await runner.run();
      await deleteElsewhere(food);
      await changeMaamoul(food);
      backend.holdSave = Completer();
      final running = runner.run();
      await pumpEventQueue();
      await changeMaamoul(food);
      backend.intercept = (request) => request.url.path.endsWith('/changes')
          ? http.Response('{}', 500)
          : null;
      backend.holdSave!.complete();
      await running;

      final stored = await database.select(database.foodTable).getSingle();
      expect(stored.deleted, isTrue);
      expect(await database.searchStoredFoods('معمول'), isEmpty);
      expect(await database.unsentOwnFoods(), isEmpty);
      expect(await database.unsentOwnFoodDeletes(), isEmpty);
    });

    test('a food made, logged and deleted offline, whose first send is '
        'answered with the food deleted on the server, is not deleted '
        'again', () async {
      final food = await addMaamoul();
      final entryId = await logFood(food);
      backend.loseAnswers = true;
      await runner.run();
      backend.loseAnswers = false;
      await deleteElsewhere(food);
      await database.deleteOwnFood(food.id);
      backend.requests.clear();

      await runner.run();

      expect(calls(), [
        'PUT /me/foods/${food.id}',
        'PUT /me/food-log/entries/$entryId',
        'GET /me/food-log/changes',
      ]);
      expect(await database.unsentOwnFoodDeletes(), isEmpty);
    });

    test('an entry waiting behind a refused change is sent by the pass that '
        'follows the pull bringing the food\'s delete', () async {
      final food = await addMaamoul();
      await runner.run();
      await changeMaamoul(food);
      answerOwnFoods(422, refusal);
      await runner.run();
      final entryId = await logFood(food);
      await runner.run();
      expect(backend.entryRequests, isEmpty);
      backend.intercept = null;
      await deleteElsewhere(food);
      backend.requests.clear();

      await runner.run();

      expect(calls(), [
        'GET /me/food-log/changes',
        'PUT /me/food-log/entries/$entryId',
        'GET /me/food-log/changes',
      ]);
      expect(await database.unsentEntries(), isEmpty);
    });

    test('a delete is sent, confirmed, and not sent again; the row stays on '
        'the phone', () async {
      final food = await addMaamoul();
      await runner.run();

      await database.deleteOwnFood(food.id);
      await runner.run();
      await runner.run();

      expect(
        backend.requestsTo('DELETE', '/me/foods/${food.id}'),
        hasLength(1),
      );
      expect(backend.ownFoods[food.id], containsPair('deleted', true));
      expect(await database.unsentOwnFoodDeletes(), isEmpty);
      final stored = await database.select(database.foodTable).getSingle();
      expect([stored.deleted, stored.sentRevision], [true, stored.revision]);
    });

    for (final status in [404, 409]) {
      test('a delete answered $status is confirmed and not sent '
          'again', () async {
        final food = await addMaamoul();
        await runner.run();
        await database.deleteOwnFood(food.id);
        backend.intercept = (request) => request.method == 'DELETE'
            ? http.Response(jsonEncode(refusal), status)
            : null;

        await runner.run();
        await runner.run();

        expect(
          backend.ownFoodRequests.where((r) => r.method == 'DELETE'),
          hasLength(1),
        );
        expect(await database.unsentOwnFoodDeletes(), isEmpty);
      });
    }

    test('a delete the server applied but whose answer was lost is sent '
        'again and confirmed by its 204', () async {
      final food = await addMaamoul();
      await runner.run();
      await database.deleteOwnFood(food.id);
      backend.loseAnswers = true;

      await runner.run();

      expect(await database.unsentOwnFoodDeletes(), hasLength(1));
      expect(backend.ownFoods[food.id], containsPair('deleted', true));

      backend.loseAnswers = false;
      await runner.run();

      expect(
        backend.requestsTo('DELETE', '/me/foods/${food.id}'),
        hasLength(2),
      );
      expect(await database.unsentOwnFoodDeletes(), isEmpty);
    });

    test('a delete that fails with a server error is tried again, and the '
        'run stops before the pull', () async {
      final food = await addMaamoul();
      await runner.run();
      await database.deleteOwnFood(food.id);
      backend.requests.clear();
      backend.intercept = (request) =>
          request.method == 'DELETE' ? http.Response('{}', 500) : null;

      await runner.run();

      expect(calls(), ['DELETE /me/foods/${food.id}']);
      expect(await database.unsentOwnFoodDeletes(), hasLength(1));
    });

    /// Makes maamoul, logs it and deletes it, all before any call.
    Future<({Food food, String entryId})> makeLogAndDelete() async {
      final food = await addMaamoul();
      final entryId = await logFood(food);
      await database.deleteOwnFood(food.id);
      return (food: food, entryId: entryId);
    }

    test('a food made, logged and deleted offline arrives with its entry: '
        'the food at its first revision, the entry, then the delete', () async {
      final (:food, :entryId) = await makeLogAndDelete();

      await runner.run();

      expect(calls(), [
        'PUT /me/foods/${food.id}',
        'PUT /me/food-log/entries/$entryId',
        'DELETE /me/foods/${food.id}',
        'GET /me/food-log/changes',
      ]);
      expect(backend.ownFoods[food.id], {
        ...maamoulJson(food.id),
        'deleted': true,
      });
      expect(backend.entries[entryId], containsPair('food_id', food.id));
      final stored = await database.select(database.foodTable).getSingle();
      expect(stored.deleted, isTrue);
      expect(stored.sentRevision, stored.revision);
      expect(await database.unsentEntries(), isEmpty);
    });

    test('the same when the app restarts after the food and the entry were '
        'sent and the delete failed: the next run only sends the delete, '
        'then pulls', () async {
      final storage = PhoneStorage();
      await database.close();
      database = storage.open(userIdFor('alice'));
      runner = SyncRunner(
        session: session,
        userId: userIdFor('alice'),
        database: database,
      );
      final (:food, :entryId) = await makeLogAndDelete();
      backend.intercept = (request) =>
          request.method == 'DELETE' ? http.Response('{}', 500) : null;
      await runner.run();
      expect(backend.ownFoods[food.id], containsPair('deleted', false));
      await database.close();

      database = storage.open(userIdFor('alice'));
      addTearDown(database.close);
      runner = SyncRunner(
        session: session,
        userId: userIdFor('alice'),
        database: database,
      );
      backend.intercept = null;
      backend.requests.clear();
      await runner.run();

      expect(calls(), [
        'DELETE /me/foods/${food.id}',
        'GET /me/food-log/changes',
      ]);
      expect(backend.ownFoods[food.id], containsPair('deleted', true));
      expect(await database.unsentOwnFoodDeletes(), isEmpty);
      expect(await database.unsentEntries(), isEmpty);
      expect(backend.entries, contains(entryId));
    });

    for (final (phase, lost, next) in [
      ('creating the food', 'PUT /me/foods/', {'food', 'entry', 'delete'}),
      ('sending the entry', 'PUT /me/food-log/entries/', {'entry', 'delete'}),
      ('deleting the food', 'DELETE /me/foods/', {'delete'}),
      ('pulling', 'GET /me/food-log/changes', <String>{}),
    ]) {
      test('a food made, logged and deleted offline, with the answer lost '
          'while $phase and the app restarted: the next run starts there and '
          'drains the queues', () async {
        final storage = PhoneStorage();
        await database.close();
        database = storage.open(userIdFor('alice'));
        runner = SyncRunner(
          session: session,
          userId: userIdFor('alice'),
          database: database,
        );
        final (:food, :entryId) = await makeLogAndDelete();
        backend.intercept = (request) {
          if ('${request.method} ${request.url.path}'.startsWith(lost)) {
            backend.loseAnswers = true;
          }
          return null;
        };
        await runner.run();
        await database.close();

        database = storage.open(userIdFor('alice'));
        addTearDown(database.close);
        runner = SyncRunner(
          session: session,
          userId: userIdFor('alice'),
          database: database,
        );
        backend.intercept = null;
        backend.loseAnswers = false;
        backend.requests.clear();
        await runner.run();

        expect(calls(), [
          if (next.contains('food')) 'PUT /me/foods/${food.id}',
          if (next.contains('entry')) 'PUT /me/food-log/entries/$entryId',
          if (next.contains('delete')) 'DELETE /me/foods/${food.id}',
          'GET /me/food-log/changes',
        ]);
        expect(backend.entries[entryId], containsPair('food_id', food.id));
        expect(backend.ownFoods[food.id], containsPair('deleted', true));
        expect(await database.unsentOwnFoods(), isEmpty);
        expect(await database.unsentOwnFoodDeletes(), isEmpty);
        expect(await database.unsentEntries(), isEmpty);
      });
    }

    test("a food made, logged and deleted while a run is past its food step "
        "gets no delete in that run: the next run creates it, sends its "
        "entry, then deletes it", () async {
      await logRice();
      backend.holdSave = Completer();
      final running = runner.run();
      await pumpEventQueue();

      final (:food, :entryId) = await makeLogAndDelete();
      backend.holdSave!.complete();
      await running;

      expect(backend.ownFoodRequests, isEmpty);
      backend.requests.clear();
      await runner.run();

      expect(calls(), [
        'PUT /me/foods/${food.id}',
        'PUT /me/food-log/entries/$entryId',
        'DELETE /me/foods/${food.id}',
        'GET /me/food-log/changes',
      ]);
    });

    test('a food the server refuses and the trainee deletes is deleted on '
        'the server with a 404, which confirms it', () async {
      final food = await addMaamoul();
      backend.intercept = (request) => request.method == 'PUT'
          ? http.Response(jsonEncode(refusal), 422)
          : null;
      await runner.run();
      await database.deleteOwnFood(food.id);

      await runner.run();

      expect(backend.ownFoodRequests.map((r) => r.method), ['PUT', 'DELETE']);
      expect(await database.unsentOwnFoodDeletes(), isEmpty);
    });

    Future<void> pull() =>
        FoodLogApi(session).pull(database, userIdFor('alice'));

    test('a pull carrying a deleted food hides it from offline search, and '
        'its old entry keeps its values', () async {
      final food = await addMaamoul();
      final entryId = await logFood(food);
      await runner.run();
      await deleteElsewhere(food);

      await runner.run();

      expect(await database.searchStoredFoods('معمول'), isEmpty);
      expect(await database.findStoredFoodByBarcode('6251003451205'), isNull);
      final logged = (await database.watchDiaryDay('2026-11-23').first).single;
      expect(
        [logged.entry.id, logged.entry.per100g.calories, logged.food.deleted],
        [entryId, 4420, true],
      );
    });

    for (final refused in [false, true]) {
      test('a pulled delete wins over a ${refused ? 'refused' : 'waiting'} '
          'change', () async {
        final food = await addMaamoul();
        await runner.run();
        await changeMaamoul(food);
        if (refused) {
          await database.customStatement('UPDATE foods SET refused = 1');
        }
        await deleteElsewhere(food);

        await pull();

        final stored = await database.select(database.foodTable).getSingle();
        expect([stored.deleted, stored.refused], [true, false]);
        expect(await database.unsentOwnFoods(), isEmpty);
        expect(await database.unsentOwnFoodDeletes(), isEmpty);
      });
    }

    test('a change answered with the food deleted on the server leaves the '
        'phone deleted', () async {
      final food = await addMaamoul();
      await runner.run();
      await deleteElsewhere(food);
      await changeMaamoul(food);

      await runner.run();

      final stored = await database.select(database.foodTable).getSingle();
      expect([stored.deleted, stored.nameAr], [true, 'معمول بالتمر']);
      expect(await database.unsentOwnFoods(), isEmpty);
    });
  });
}

/// Holds the first read of the pull marker: [started] completes when it
/// begins, and it goes on when [release] completes.
class _HoldMarkerRead extends QueryInterceptor {
  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (statement.contains('pull_marker') && !started.isCompleted) {
      started.complete();
      await release.future;
    }
    return executor.runSelect(statement, args);
  }
}
