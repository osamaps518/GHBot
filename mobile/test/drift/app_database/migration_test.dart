import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghbot/core/database.dart';

import 'generated/schema.dart';
import 'generated/schema_v1.dart' as v1;
import 'generated/schema_v2.dart' as v2;
import 'generated/schema_v3.dart' as v3;
import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;
import 'generated/schema_v6.dart' as v6;
import 'generated/schema_v7.dart' as v7;
import 'generated/schema_v8.dart' as v8;

const _profileV1 = v1.ProfileData(
  birthYear: 1996,
  birthMonth: 3,
  sex: 'female',
  heightCm: 167.5,
  weightKg: 63.25,
  activityLevel: 'lightlyActive',
  goal: 'gain',
);

const _targetsV1 = v1.TargetsData(
  calories: 2210,
  proteinG: 176,
  fatG: 49,
  carbsG: 266,
  maintenanceCalories: 2760,
  atMinimum: 1,
  aboveTestedAge: 0,
  goal: 'lose',
  goalAdjustmentPercent: -20,
);

const _riceV2 = v2.FoodsData(
  id: 'rice',
  nameAr: 'أرز أبيض مطبوخ',
  nameEn: 'Cooked white rice',
  caloriesPer100g: 1300,
  proteinPer100g: 27,
  carbsPer100g: 282,
  fatPer100g: 3,
);

const _entryV2 = v2.FoodLogEntriesData(
  id: 'entry-1',
  foodId: 'rice',
  meal: 'lunch',
  diaryDay: '2026-11-23',
  grams: 1500,
  caloriesPer100g: 1300,
  proteinPer100g: 27,
  carbsPer100g: 282,
  fatPer100g: 3,
  calories: 1950,
  protein: 41,
  carbs: 423,
  fat: 5,
  loggedAt: 1795435200,
);

const _riceV3 = v3.FoodsData(
  id: 'rice',
  nameAr: 'أرز أبيض مطبوخ',
  nameEn: 'Cooked white rice',
  caloriesPer100g: 1300,
  proteinPer100g: 27,
  carbsPer100g: 282,
  fatPer100g: 3,
);

const _entryV3 = v3.FoodLogEntriesData(
  id: 'entry-1',
  foodId: 'rice',
  meal: 'lunch',
  diaryDay: '2026-11-23',
  grams: 1500,
  caloriesPer100g: 1300,
  proteinPer100g: 27,
  carbsPer100g: 282,
  fatPer100g: 3,
  calories: 1950,
  protein: 41,
  carbs: 423,
  fat: 5,
  loggedAt: 1795435200,
  revision: 2,
  sentRevision: 1,
  deleted: 0,
  refused: 0,
);

const _targetsV3 = v3.TargetsData(
  calories: 2210,
  proteinG: 176,
  fatG: 49,
  carbsG: 266,
  maintenanceCalories: 2760,
  atMinimum: 0,
  aboveTestedAge: 1,
  goal: 'lose',
  goalAdjustmentPercent: -20,
);

const _riceV4 = v4.FoodsData(
  id: 'rice',
  nameAr: 'أرز أبيض مطبوخ',
  nameEn: 'Cooked white rice',
  caloriesPer100g: 1300,
  proteinPer100g: 27,
  carbsPer100g: 282,
  fatPer100g: 3,
);

const _entryV4 = v4.FoodLogEntriesData(
  id: 'entry-1',
  foodId: 'rice',
  meal: 'lunch',
  diaryDay: '2026-11-23',
  grams: 1500,
  caloriesPer100g: 1300,
  proteinPer100g: 27,
  carbsPer100g: 282,
  fatPer100g: 3,
  calories: 1950,
  protein: 41,
  carbs: 423,
  fat: 5,
  loggedAt: 1795435200,
  revision: 2,
  sentRevision: 1,
  deleted: 0,
  refused: 0,
);

const _customTargetsV4 = v4.TargetsData(
  calories: 2500,
  proteinG: 180,
  fatG: 70,
  carbsG: 283,
  maintenanceCalories: 2760,
  atMinimum: 0,
  aboveTestedAge: 0,
  goal: 'lose',
  goalAdjustmentPercent: -20,
  custom: 1,
  macrosAdjusted: 0,
  recommendedCalories: 2210,
  recommendedProteinG: 176,
  recommendedFatG: 49,
  recommendedCarbsG: 266,
);

/// Upgrades each exported schema to every later one, and checks that the
/// cached profile and targets survive (docs/decisions.md, 24), and the
/// diary too.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('each upgrade gives the exported schema', () {
    const versions = GeneratedHelper.versions;
    for (final (i, fromVersion) in versions.indexed) {
      for (final toVersion in versions.skip(i + 1)) {
        test('from $fromVersion to $toVersion', () async {
          final schema = await verifier.schemaAt(fromVersion);
          final db = AppDatabase(schema.newConnection());
          await verifier.migrateAndValidate(db, toVersion);
          await db.close();
        });
      }
    }
  });

  test('upgrading from 1 to 2 keeps the profile and targets', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 1,
      newVersion: 2,
      createOld: v1.DatabaseAtV1.new,
      createNew: v2.DatabaseAtV2.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.profile, _profileV1);
        batch.insert(oldDb.targets, _targetsV1);
      },
      validateItems: (newDb) async {
        expect(
          (await newDb.select(newDb.profile).getSingle()).toJson(),
          _profileV1.toJson(),
        );
        expect(
          (await newDb.select(newDb.targets).getSingle()).toJson(),
          _targetsV1.toJson(),
        );
      },
    );
  });

  test('upgrading from 2 to 3 keeps the entries, each waiting to be sent '
      'for the first time', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 2,
      newVersion: 3,
      createOld: v2.DatabaseAtV2.new,
      createNew: v3.DatabaseAtV3.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.foods, _riceV2);
        batch.insert(oldDb.foodLogEntries, _entryV2);
      },
      validateItems: (newDb) async {
        final entry = await newDb.select(newDb.foodLogEntries).getSingle();
        expect(entry.toJson(), {
          ..._entryV2.toJson(),
          'revision': 1,
          'sentRevision': 0,
          'deleted': 0,
          'refused': 0,
        });
      },
    );
  });

  test('upgrading from 3 to 4 keeps the entries, and the targets as '
      'recommended ones', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 3,
      newVersion: 4,
      createOld: v3.DatabaseAtV3.new,
      createNew: v4.DatabaseAtV4.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.foods, _riceV3);
        batch.insert(oldDb.foodLogEntries, _entryV3);
        batch.insert(oldDb.targets, _targetsV3);
      },
      validateItems: (newDb) async {
        expect(
          (await newDb.select(newDb.foodLogEntries).getSingle()).toJson(),
          _entryV3.toJson(),
        );
        expect((await newDb.select(newDb.targets).getSingle()).toJson(), {
          ..._targetsV3.toJson(),
          'custom': 0,
          'macrosAdjusted': 0,
          'recommendedCalories': 2210,
          'recommendedProteinG': 176,
          'recommendedFatG': 49,
          'recommendedCarbsG': 266,
        });
      },
    );
  });

  test('upgrading from 4 to 5 keeps the entries and targets, with no pull '
      'marker, so the first pull brings everything', () async {
    await verifier.testWithDataIntegrity(
      oldVersion: 4,
      newVersion: 5,
      createOld: v4.DatabaseAtV4.new,
      createNew: v5.DatabaseAtV5.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.foods, _riceV4);
        batch.insert(oldDb.foodLogEntries, _entryV4);
        batch.insert(oldDb.targets, _customTargetsV4);
      },
      validateItems: (newDb) async {
        expect(
          (await newDb.select(newDb.foodLogEntries).getSingle()).toJson(),
          _entryV4.toJson(),
        );
        expect(
          (await newDb.select(newDb.targets).getSingle()).toJson(),
          _customTargetsV4.toJson(),
        );
        expect(await newDb.select(newDb.pullMarker).get(), isEmpty);
      },
    );
  });

  test('upgrading from 5 to 6 keeps the foods as catalog foods with nothing '
      'to send, and the entries, sent and unsent', () async {
    const rice = v5.FoodsData(
      id: 'rice',
      nameAr: 'أرز أبيض مطبوخ',
      nameEn: 'Cooked white rice',
      caloriesPer100g: 1300,
      proteinPer100g: 27,
      carbsPer100g: 282,
      fatPer100g: 3,
    );
    const sent = v5.FoodLogEntriesData(
      id: 'entry-sent',
      foodId: 'rice',
      meal: 'lunch',
      diaryDay: '2026-11-23',
      grams: 1500,
      caloriesPer100g: 1300,
      proteinPer100g: 27,
      carbsPer100g: 282,
      fatPer100g: 3,
      calories: 1950,
      protein: 41,
      carbs: 423,
      fat: 5,
      loggedAt: 1795435200,
      revision: 1,
      sentRevision: 1,
      deleted: 0,
      refused: 0,
    );
    final unsent = sent.copyWith(id: 'entry-unsent', revision: 2);
    await verifier.testWithDataIntegrity(
      oldVersion: 5,
      newVersion: 6,
      createOld: v5.DatabaseAtV5.new,
      createNew: v6.DatabaseAtV6.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.foods, rice);
        batch.insertAll(oldDb.foodLogEntries, [sent, unsent]);
      },
      validateItems: (newDb) async {
        expect((await newDb.select(newDb.foods).getSingle()).toJson(), {
          ...rice.toJson(),
          'own': 0,
          'barcode': null,
          'revision': 0,
          'sentRevision': 0,
          'refused': 0,
        });
        expect(
          [
            for (final entry in await newDb.select(newDb.foodLogEntries).get())
              entry.toJson(),
          ],
          [sent.toJson(), unsent.toJson()],
        );
      },
    );
  });

  test('upgrading from 6 to 7 keeps the entries, sent and unsent, with no '
      'unit, gives the foods no units, and clears the pull marker so the next '
      'pull brings the foods again with theirs', () async {
    const rice = v6.FoodsData(
      id: 'rice',
      nameAr: 'أرز أبيض مطبوخ',
      nameEn: 'Cooked white rice',
      caloriesPer100g: 1300,
      proteinPer100g: 27,
      carbsPer100g: 282,
      fatPer100g: 3,
      own: 0,
      revision: 0,
      sentRevision: 0,
      refused: 0,
    );
    const sent = v6.FoodLogEntriesData(
      id: 'entry-sent',
      foodId: 'rice',
      meal: 'lunch',
      diaryDay: '2026-11-23',
      grams: 1500,
      caloriesPer100g: 1300,
      proteinPer100g: 27,
      carbsPer100g: 282,
      fatPer100g: 3,
      calories: 1950,
      protein: 41,
      carbs: 423,
      fat: 5,
      loggedAt: 1795435200,
      revision: 1,
      sentRevision: 1,
      deleted: 0,
      refused: 0,
    );
    final unsent = sent.copyWith(id: 'entry-unsent', revision: 2);
    await verifier.testWithDataIntegrity(
      oldVersion: 6,
      newVersion: 7,
      createOld: v6.DatabaseAtV6.new,
      createNew: v7.DatabaseAtV7.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insert(oldDb.foods, rice);
        batch.insertAll(oldDb.foodLogEntries, [sent, unsent]);
        batch.insert(oldDb.pullMarker, const v6.PullMarkerData(marker: 'm1'));
      },
      validateItems: (newDb) async {
        expect((await newDb.select(newDb.foods).getSingle()).toJson(), {
          ...rice.toJson(),
          'units': '{}',
          'density': null,
        });
        expect(
          [
            for (final entry in await newDb.select(newDb.foodLogEntries).get())
              entry.toJson(),
          ],
          [
            for (final entry in [sent, unsent])
              {
                ...entry.toJson(),
                'unit': null,
                'unitCount': null,
                'unitGrams': null,
              },
          ],
        );
        expect(await newDb.select(newDb.pullMarker).get(), isEmpty);
      },
    );
  });

  test('upgrading from 7 to 8 keeps every food and entry, none deleted, '
      'and the pull marker', () async {
    const rice = v7.FoodsData(
      id: 'rice',
      nameAr: 'أرز أبيض مطبوخ',
      nameEn: 'Cooked white rice',
      caloriesPer100g: 1300,
      proteinPer100g: 27,
      carbsPer100g: 282,
      fatPer100g: 3,
      units: '{}',
      own: 0,
      revision: 0,
      sentRevision: 0,
      refused: 0,
    );
    final maamoul = rice.copyWith(
      id: 'maamoul',
      nameAr: const Value('معمول بالتمر'),
      own: 1,
      barcode: const Value('6251003451205'),
      revision: 2,
      sentRevision: 1,
    );
    const entry = v7.FoodLogEntriesData(
      id: 'entry',
      foodId: 'maamoul',
      meal: 'lunch',
      diaryDay: '2026-11-23',
      grams: 500,
      caloriesPer100g: 4420,
      proteinPer100g: 56,
      carbsPer100g: 640,
      fatPer100g: 182,
      calories: 2210,
      protein: 28,
      carbs: 320,
      fat: 91,
      loggedAt: 1795435200,
      revision: 1,
      sentRevision: 1,
      deleted: 0,
      refused: 0,
    );
    await verifier.testWithDataIntegrity(
      oldVersion: 7,
      newVersion: 8,
      createOld: v7.DatabaseAtV7.new,
      createNew: v8.DatabaseAtV8.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.foods, [rice, maamoul]);
        batch.insert(oldDb.foodLogEntries, entry);
        batch.insert(oldDb.pullMarker, const v7.PullMarkerData(marker: 'm1'));
      },
      validateItems: (newDb) async {
        expect(
          [
            for (final food in await newDb.select(newDb.foods).get())
              food.toJson(),
          ],
          [
            for (final food in [rice, maamoul])
              {...food.toJson(), 'deleted': 0},
          ],
        );
        expect(
          (await newDb.select(newDb.foodLogEntries).getSingle()).toJson(),
          entry.toJson(),
        );
        expect((await newDb.select(newDb.pullMarker).getSingle()).marker, 'm1');
      },
    );
  });

  test('a file caught just before its upgrade writes the schema version '
      'upgrades at the next launch', () async {
    final directory = await Directory.systemTemp.createTemp('ghbot_migration');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/app.sqlite');
    final old = v6.DatabaseAtV6(NativeDatabase(file));
    await old
        .into(old.pullMarker)
        .insert(const v6.PullMarkerData(marker: 'm1'));
    await old.close();

    final killed = _CopyBeforeVersion(
      NativeDatabase(file),
      8,
      () => [
        for (final suffix in ['', '-journal'])
          if (File('${file.path}$suffix').existsSync())
            File('${file.path}$suffix')
                .copySync('${directory.path}/killed.sqlite$suffix'),
      ],
    );
    await killed.select(killed.foodTable).get();
    await killed.close();

    final next = AppDatabase(
      NativeDatabase(File('${directory.path}/killed.sqlite')),
    );
    addTearDown(next.close);
    expect(await next.select(next.foodTable).get(), isEmpty);
    expect(await next.select(next.pullMarkerTable).get(), isEmpty);
  });
}

/// A database that runs [copy] just before it writes schema version
/// [version]: what the file holds then is what a kill at that moment leaves.
class _CopyBeforeVersion extends AppDatabase {
  _CopyBeforeVersion(super.executor, this.version, this.copy);

  final int version;
  final void Function() copy;

  @override
  Future<void> customStatement(String statement, [List<dynamic>? args]) {
    if (statement == 'pragma user_version = $version') copy();
    return super.customStatement(statement, args);
  }
}
