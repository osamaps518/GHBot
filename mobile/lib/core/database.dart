import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../food_log/entry.dart';
import '../food_log/entry_table.dart';
import '../food_log/meal.dart';
import '../food_log/pull_marker_table.dart';
import '../foods/food.dart';
import '../foods/food_table.dart';
import '../profiles/profile.dart';
import '../profiles/profile_table.dart';
import '../targets/targets.dart';
import '../targets/targets_table.dart';
import 'database.steps.dart';

part 'database.g.dart';

/// Opens `<userId>.sqlite` in `user_data/` under the app support folder.
AppDatabase openUserDatabase(String userId) => AppDatabase(
  driftDatabase(
    name: userId,
    native: DriftNativeOptions(
      databaseDirectory: () async =>
          '${(await getApplicationSupportDirectory()).path}/user_data',
    ),
  ),
);

/// [food] as a `foods` row, every column set.
FoodTableCompanion foodRow(Food food) => FoodTableCompanion.insert(
  id: food.id,
  nameAr: Value(food.nameAr),
  nameEn: Value(food.nameEn),
  caloriesPer100g: food.per100g.calories,
  proteinPer100g: food.per100g.protein,
  carbsPer100g: food.per100g.carbs,
  fatPer100g: food.per100g.fat,
  units: Value(food.units),
  density: Value(food.density),
  own: Value(food.own),
  barcode: Value(food.barcode),
  revision: Value(food.revision),
  sentRevision: Value(food.sentRevision),
  refused: Value(food.refused),
  deleted: Value(food.deleted),
);

/// One user's data on the phone, in its own file (decision 25).
@DriftDatabase(
  tables: [
    ProfileTable,
    TargetsTable,
    FoodTable,
    FoodLogEntryTable,
    PullMarkerTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 8;

  /// Sends once each time [addOwnFood], [changeOwnFood] or [deleteOwnFood]
  /// saves a food. Storing a food the server sent doesn't (decision 31).
  Stream<void> get ownFoodSaved => _ownFoodSaved.stream;
  final _ownFoodSaved = StreamController<void>.broadcast();

  /// Closes the database as before, and [ownFoodSaved] with it.
  @override
  Future<void> close() {
    unawaited(_ownFoodSaved.close());
    return super.close();
  }

  /// Each step brings the file from one exported schema (`drift_schemas/`)
  /// to the next. Version 2 adds the foods and the diary. Version 3 adds
  /// what sending entries needs (decision 31); entries logged before it are
  /// unsent. Version 4 adds custom targets (decision 37); targets stored
  /// before it are recommended ones, so they are their own recommended
  /// values. Version 5 adds the pull marker (decision 31); with none stored,
  /// the first pull brings everything. Version 6 adds own foods (#65); foods
  /// stored before it are catalog foods at revision 0, with nothing to send.
  /// Version 7 adds units to foods and entries (decision 39) and clears the
  /// pull marker, so the next pull brings every entry again with its food,
  /// now carrying units. Version 8 adds deleted own foods (#66); none is
  /// deleted yet, so nothing else changes.
  ///
  /// The whole upgrade runs in one transaction, steps and schema version
  /// writes together, so one that is interrupted leaves the file as it was
  /// and runs again on the next launch; drift doesn't do this by itself.
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) {
      final steps = migrationSteps(
        from1To2: (m, schema) async {
          await m.createTable(schema.foods);
          await m.createTable(schema.foodLogEntries);
          await m.createIndex(schema.foodLogEntriesDiaryDay);
        },
        from2To3: (m, schema) async {
          final entries = schema.foodLogEntries;
          await m.addColumn(entries, entries.revision);
          await m.addColumn(entries, entries.sentRevision);
          await m.addColumn(entries, entries.deleted);
          await m.addColumn(entries, entries.refused);
        },
        from3To4: (m, schema) async {
          final targets = schema.targets;
          await m.alterTable(
            TableMigration(
              targets,
              columnTransformer: {
                targets.custom: const Constant(0),
                targets.macrosAdjusted: const Constant(0),
                targets.recommendedCalories: targets.calories,
                targets.recommendedProteinG: targets.proteinG,
                targets.recommendedFatG: targets.fatG,
                targets.recommendedCarbsG: targets.carbsG,
              },
              newColumns: [
                targets.custom,
                targets.macrosAdjusted,
                targets.recommendedCalories,
                targets.recommendedProteinG,
                targets.recommendedFatG,
                targets.recommendedCarbsG,
              ],
            ),
          );
        },
        from4To5: (m, schema) async {
          await m.createTable(schema.pullMarker);
        },
        from5To6: (m, schema) async {
          final foods = schema.foods;
          await m.addColumn(foods, foods.own);
          await m.addColumn(foods, foods.barcode);
          await m.addColumn(foods, foods.revision);
          await m.addColumn(foods, foods.sentRevision);
          await m.addColumn(foods, foods.refused);
        },
        from6To7: (m, schema) async {
          final foods = schema.foods;
          await m.addColumn(foods, foods.units);
          await m.addColumn(foods, foods.density);
          final entries = schema.foodLogEntries;
          await m.addColumn(entries, entries.unit);
          await m.addColumn(entries, entries.unitCount);
          await m.addColumn(entries, entries.unitGrams);
          await m.database.delete(schema.pullMarker).go();
        },
        from7To8: (m, schema) async {
          await m.addColumn(schema.foods, schema.foods.deleted);
        },
      );
      return transaction(
        () => m.runMigrationSteps(from: from, to: to, steps: steps),
      );
    },
  );

  /// The stored profile and targets, or null when nothing is stored.
  Future<({Profile profile, Targets targets})?> readProfileAndTargets() async {
    final profile = await select(profileTable).getSingleOrNull();
    final targets = await select(targetsTable).getSingleOrNull();
    if (profile == null || targets == null) return null;
    return (profile: profile, targets: targets);
  }

  /// Removes the stored profile and targets.
  Future<void> clearProfileAndTargets() => transaction(() async {
    await delete(profileTable).go();
    await delete(targetsTable).go();
  });

  /// Replaces what is stored with [profile] and [targets], both or neither.
  Future<void> storeProfileAndTargets(Profile profile, Targets targets) =>
      transaction(() async {
        await clearProfileAndTargets();
        await into(profileTable).insert(
          ProfileTableCompanion.insert(
            birthYear: profile.birthYear,
            birthMonth: profile.birthMonth,
            sex: profile.sex,
            heightCm: profile.heightCm,
            weightKg: profile.weightKg,
            activityLevel: profile.activityLevel,
            goal: profile.goal,
          ),
        );
        await into(targetsTable).insert(
          TargetsTableCompanion.insert(
            calories: targets.calories,
            proteinG: targets.proteinG,
            fatG: targets.fatG,
            carbsG: targets.carbsG,
            maintenanceCalories: targets.maintenanceCalories,
            atMinimum: targets.atMinimum,
            aboveTestedAge: targets.aboveTestedAge,
            goal: targets.goal,
            goalAdjustmentPercent: targets.goalAdjustmentPercent,
            custom: targets.custom,
            macrosAdjusted: targets.macrosAdjusted,
            recommendedCalories: targets.recommendedCalories,
            recommendedProteinG: targets.recommendedProteinG,
            recommendedFatG: targets.recommendedFatG,
            recommendedCarbsG: targets.recommendedCarbsG,
          ),
        );
      });

  /// Adds [food] to the phone's foods, or updates the copy stored before,
  /// unless that copy is an own food with a change the server hasn't
  /// confirmed, refused or not: the trainee's change waits to be sent. Two
  /// exceptions make a delete final (decision 31): a copy that is deleted
  /// always replaces the stored one, so the server's delete wins over a
  /// waiting or refused change; and a copy that isn't deleted never
  /// replaces a deleted one, so a stale copy, such as the one an open screen
  /// logs an entry with, can't undo a delete. A copy that isn't deleted
  /// doesn't replace one with a newer revision or a higher acknowledged
  /// revision either, so that stale copy can't make a confirmed food look
  /// unsent.
  Future<void> storeFood(Food food) {
    final row = foodRow(food);
    return into(foodTable).insert(
      row,
      onConflict: DoUpdate.withExcluded(
        (_, _) => row,
        where: (old, excluded) =>
            excluded.deleted |
            (old.revision.isSmallerOrEqual(old.sentRevision) &
                old.deleted.not() &
                excluded.revision.isBiggerOrEqual(old.revision) &
                excluded.sentRevision.isBiggerOrEqual(old.sentRevision)),
      ),
    );
  }

  /// Adds the trainee's own food on the phone and returns it, at revision
  /// 1 and waiting to be sent (decision 31). Its ID is a UUIDv7, made here.
  /// A name not given is null. Throws an [ArgumentError] and saves nothing
  /// when the server would refuse it (decision 38).
  Future<Food> addOwnFood({
    required String? nameAr,
    required String? nameEn,
    required Nutrients per100g,
    required String? barcode,
  }) async {
    if (!passesOwnFoodChecks(
      nameAr: nameAr,
      nameEn: nameEn,
      per100g: per100g,
      barcode: barcode,
    )) {
      throw ArgumentError('The server would refuse this food.');
    }
    final food = Food(
      id: const Uuid().v7(),
      nameAr: nameAr,
      nameEn: nameEn,
      per100g: per100g,
      own: true,
      barcode: barcode,
      revision: 1,
    );
    await storeFood(food);
    _ownFoodSaved.add(null);
    return food;
  }

  /// Changes the own food [food] to the given values and returns it as
  /// stored. The revision rises by 1 and a refusal is cleared, so the food
  /// is sent again (decision 31). Throws an [ArgumentError] and changes
  /// nothing when the server would refuse the values (decision 38). A food
  /// that is deleted, which a pull can do meanwhile, doesn't change: it is
  /// returned as it is, with `deleted` true.
  Future<Food> changeOwnFood(
    Food food, {
    required String? nameAr,
    required String? nameEn,
    required Nutrients per100g,
    required String? barcode,
  }) async {
    if (!passesOwnFoodChecks(
      nameAr: nameAr,
      nameEn: nameEn,
      per100g: per100g,
      barcode: barcode,
    )) {
      throw ArgumentError('The server would refuse this food.');
    }
    return _writeOwnFood(
      food.id,
      (stored) => FoodTableCompanion(
        nameAr: Value(nameAr),
        nameEn: Value(nameEn),
        caloriesPer100g: Value(per100g.calories),
        proteinPer100g: Value(per100g.protein),
        carbsPer100g: Value(per100g.carbs),
        fatPer100g: Value(per100g.fat),
        barcode: Value(barcode),
        revision: Value(stored.revision + 1),
        refused: const Value(false),
      ),
    );
  }

  /// Marks the own food [id] deleted, raises its revision by 1, and returns
  /// it as stored. The row stays, for the diary (decision 31). A food that
  /// is deleted already is returned as it is.
  Future<Food> deleteOwnFood(String id) => _writeOwnFood(
    id,
    (stored) => FoodTableCompanion(
      deleted: const Value(true),
      revision: Value(stored.revision + 1),
    ),
  );

  /// Writes [changes] to the own food [id] unless it is deleted, sends
  /// [ownFoodSaved] when it wrote, and returns the food as stored after.
  Future<Food> _writeOwnFood(
    String id,
    FoodTableCompanion Function(Food stored) changes,
  ) => transaction(() async {
    final row = select(foodTable)..where((food) => food.id.equals(id));
    final stored = await row.getSingle();
    if (!stored.own || stored.deleted) return stored;
    await (update(
      foodTable,
    )..where((food) => food.id.equals(id))).write(changes(stored));
    _ownFoodSaved.add(null);
    return row.getSingle();
  });

  /// The phone's rows of the foods with the IDs [ids], deleted or not.
  Future<List<Food>> storedFoods(Iterable<String> ids) =>
      (select(foodTable)..where((food) => food.id.isIn(ids))).get();

  /// The phone's row of the food [id], deleted or not, or null.
  Future<Food?> storedFood(String id) => (select(
    foodTable,
  )..where((food) => food.id.equals(id))).getSingleOrNull();

  late final _deletedIds =
      (selectOnly(foodTable)
            ..addColumns([foodTable.id])
            ..where(foodTable.deleted))
          .map((row) => row.read(foodTable.id)!);

  /// The IDs of the foods deleted on the phone.
  Future<Set<String>> deletedFoodIds() async =>
      (await _deletedIds.get()).toSet();

  /// [deletedFoodIds] now, and again after any change to the foods, however
  /// it came, a pull included.
  Stream<Set<String>> watchDeletedFoodIds() =>
      _deletedIds.watch().map((ids) => ids.toSet());

  /// The own foods with a new food or change the server hasn't confirmed
  /// and will be sent, in the order they were made. A deleted food isn't
  /// one, except when it never reached the server: that one is created
  /// first, so its entries are accepted, and its delete is in
  /// [unsentOwnFoodDeletes] (decision 31). A change made after the last send
  /// of a deleted food loses to the delete.
  Future<List<Food>> unsentOwnFoods() =>
      (select(foodTable)
            ..where(_ownFoodUnsent)
            ..orderBy([(food) => OrderingTerm.asc(food.id)]))
          .get();

  /// The food [id] as it is now, when it is one of [unsentOwnFoods]; null
  /// when a delete or a pull has taken it out of them since (decision 31).
  Future<Food?> unsentOwnFood(String id) =>
      (select(foodTable)
            ..where((food) => food.id.equals(id) & _ownFoodUnsent(food)))
          .getSingleOrNull();

  /// Whether [food] is one of [unsentOwnFoods].
  Expression<bool> _ownFoodUnsent($FoodTableTable food) =>
      food.revision.isBiggerThan(food.sentRevision) &
      food.refused.not() &
      (food.deleted.not() | food.sentRevision.equals(0));

  /// The deleted own foods whose delete the server hasn't confirmed, in the
  /// order they were made: those the server has, or has refused. One that
  /// never reached the server and isn't refused waits for [unsentOwnFoods]
  /// to make it first, or a delete would answer 404 and leave its entries
  /// refused (decision 31).
  Future<List<Food>> unsentOwnFoodDeletes() =>
      (select(foodTable)
            ..where(
              (food) =>
                  food.deleted &
                  food.revision.isBiggerThan(food.sentRevision) &
                  (food.sentRevision.isBiggerThanValue(0) | food.refused),
            )
            ..orderBy([(food) => OrderingTerm.asc(food.id)]))
          .get();

  /// The phone's foods whose Arabic or English name contains [query],
  /// ignoring case, the trainee's own first, as the server ranks them,
  /// without deleted ones. This is the search without a connection
  /// (decision 20).
  Future<List<Food>> searchStoredFoods(String query) async {
    final typed = query.toLowerCase();
    bool matches(String? name) =>
        name != null && name.toLowerCase().contains(typed);
    final foods =
        await (select(foodTable)
              ..where((food) => food.deleted.not())
              ..orderBy([
                (food) => OrderingTerm.desc(food.own),
                (food) => OrderingTerm.asc(food.id),
              ]))
            .get();
    return [
      for (final food in foods)
        if (matches(food.nameAr) || matches(food.nameEn)) food,
    ];
  }

  /// The phone's food with the barcode [code], or with its twin (see
  /// [barcodeTwins]). When several have it, the trainee's own wins over a
  /// catalog food, and of own foods the newest, which has the largest
  /// UUIDv7 ID, as on the server (decision 40). A deleted food has none.
  /// Null when none has it.
  Future<Food?> findStoredFoodByBarcode(String code) =>
      (select(foodTable)
            ..where(
              (food) =>
                  food.barcode.isIn(barcodeTwins(code)) & food.deleted.not(),
            )
            ..orderBy([
              (food) => OrderingTerm.desc(food.own),
              (food) => OrderingTerm.desc(food.id),
            ])
            ..limit(1))
          .getSingleOrNull();

  /// Logs [amount] of [food] into [meal] on [diaryDay]
  /// (`YYYY-MM-DD`), with totals calculated on the phone (decision 33), and
  /// keeps the food for offline search. Both or neither are saved.
  ///
  /// The entry's ID is a UUIDv7, made here. [diaryDay] is the day the diary
  /// shows, which can be before [loggedAt]'s (decision 34). Throws an
  /// [ArgumentError] and saves nothing when the server would refuse the
  /// entry.
  ///
  /// An own food is logged as the phone stores it now, not as [food] was
  /// read earlier. When that row is deleted, nothing is saved and the
  /// result is false (decision 31). True when the entry was saved.
  Future<bool> logEntry({
    required Food food,
    required DiaryMeal meal,
    required EntryAmount amount,
    required String diaryDay,
    required DateTime loggedAt,
  }) => transaction(() async {
    final stored = await storedFood(food.id);
    if (stored != null && stored.own) {
      if (stored.deleted) return false;
      food = stored;
    }
    final totals = entryTotals(food.per100g, amount.grams);
    _checkForServer(meal.meal, meal.name, amount, food.per100g, totals);
    await storeFood(food);
    await into(foodLogEntryTable).insert(
      FoodLogEntryTableCompanion.insert(
        id: const Uuid().v7(),
        foodId: food.id,
        meal: meal.meal,
        mealName: Value(meal.name),
        diaryDay: diaryDay,
        grams: amount.grams,
        unit: Value(amount.unit),
        unitCount: Value(amount.count),
        unitGrams: Value(amount.unitGrams),
        caloriesPer100g: food.per100g.calories,
        proteinPer100g: food.per100g.protein,
        carbsPer100g: food.per100g.carbs,
        fatPer100g: food.per100g.fat,
        calories: totals.calories,
        protein: totals.protein,
        carbs: totals.carbs,
        fat: totals.fat,
        loggedAt: loggedAt.toUtc(),
      ),
    );
    return true;
  });

  /// Changes an entry's amount to [amount], which sets its grams and its
  /// unit fields, none for grams. The caller picks the grams per unit: the
  /// entry's own to change the count, the food's current one to change the
  /// unit. The totals are calculated from the entry's own values per 100 g,
  /// not its food's current ones (decisions 21 and 30). The change raises
  /// the revision and clears a refusal, so the entry is sent again. Throws
  /// an [ArgumentError] and changes nothing when the server would refuse
  /// it. An entry sync removed meanwhile, because the server deleted it,
  /// stays removed.
  Future<void> changeAmount(String entryId, EntryAmount amount) =>
      transaction(() async {
        final entry = await (select(
          foodLogEntryTable,
        )..where((row) => row.id.equals(entryId))).getSingleOrNull();
        if (entry == null) return;
        final totals = entryTotals(entry.per100g, amount.grams);
        _checkForServer(
          entry.meal,
          entry.mealName,
          amount,
          entry.per100g,
          totals,
        );
        await (update(
          foodLogEntryTable,
        )..where((row) => row.id.equals(entryId))).write(
          FoodLogEntryTableCompanion(
            grams: Value(amount.grams),
            unit: Value(amount.unit),
            unitCount: Value(amount.count),
            unitGrams: Value(amount.unitGrams),
            calories: Value(totals.calories),
            protein: Value(totals.protein),
            carbs: Value(totals.carbs),
            fat: Value(totals.fat),
            revision: Value(entry.revision + 1),
            refused: const Value(false),
          ),
        );
      });

  /// Marks an entry deleted and raises its revision; the diary hides it.
  /// The row stays until the server confirms the delete. Like a change, it
  /// clears a refusal, so the delete is sent.
  Future<void> deleteEntry(String entryId) =>
      (update(foodLogEntryTable)..where((row) => row.id.equals(entryId))).write(
        FoodLogEntryTableCompanion.custom(
          revision: foodLogEntryTable.revision + const Constant(1),
          deleted: const Constant(true),
          refused: const Constant(false),
        ),
      );

  /// Moves an entry to [diaryDay] (`YYYY-MM-DD`), in the same meal. Only
  /// its diary day changes. Like a change, it raises the revision and
  /// clears a refusal, so the entry is sent again (decision 34). Moving an
  /// entry to the day it is on changes nothing.
  Future<void> moveEntry(String entryId, String diaryDay) =>
      (update(foodLogEntryTable)..where(
            (row) =>
                row.id.equals(entryId) & row.diaryDay.equals(diaryDay).not(),
          ))
          .write(
            FoodLogEntryTableCompanion.custom(
              diaryDay: Variable(diaryDay),
              revision: foodLogEntryTable.revision + const Constant(1),
              refused: const Constant(false),
            ),
          );

  /// The entries with a change the server hasn't confirmed, deleted ones
  /// too, in the order they were logged.
  Future<List<FoodLogEntry>> unsentEntries() =>
      (select(foodLogEntryTable)
            ..where((row) => _unsent)
            ..orderBy([
              (row) => OrderingTerm.asc(row.loggedAt),
              (row) => OrderingTerm.asc(row.id),
            ]))
          .get();

  /// The [unsentEntries] that can be sent now: not those of an own food
  /// with a change the server hasn't confirmed, refused or not, since the
  /// server would refuse an entry of a food it doesn't have. They wait for
  /// a later run. A food the server has, even with an unsent delete, doesn't
  /// make them wait: the server accepts entries of the trainee's deleted
  /// foods (decision 31). A deleted entry goes all the same: a delete
  /// doesn't need its food.
  Future<List<FoodLogEntry>> entriesToSend() {
    final foodWaits = existsQuery(
      select(foodTable)..where(
        (food) =>
            food.id.equalsExp(foodLogEntryTable.foodId) &
            food.revision.isBiggerThan(food.sentRevision) &
            (food.deleted.not() | food.sentRevision.equals(0)),
      ),
    );
    return (select(foodLogEntryTable)
          ..where((row) => _unsent & (row.deleted | foodWaits.not()))
          ..orderBy([
            (row) => OrderingTerm.asc(row.loggedAt),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
  }

  /// How many entries [unsentEntries] has. The stream sends again after
  /// every change.
  Stream<int> watchUnsentCount() {
    final count = foodLogEntryTable.id.count();
    return (selectOnly(foodLogEntryTable)
          ..addColumns([count])
          ..where(_unsent))
        .map((row) => row.read(count)!)
        .watchSingle();
  }

  /// An entry with a change the server hasn't confirmed and will be sent.
  Expression<bool> get _unsent =>
      foodLogEntryTable.revision.isBiggerThan(foodLogEntryTable.sentRevision) &
      foodLogEntryTable.refused.not();

  /// Throws an [ArgumentError] when the server would refuse an entry with
  /// these values.
  void _checkForServer(
    Meal meal,
    String? mealName,
    EntryAmount amount,
    Nutrients per100g,
    Nutrients totals,
  ) {
    if (!passesServerChecks(
      meal: meal,
      mealName: mealName,
      amount: amount,
      per100g: per100g,
      totals: totals,
    )) {
      throw ArgumentError('The server would refuse this entry.');
    }
  }

  /// The entries of [diaryDay] (`YYYY-MM-DD`) with their foods, in the
  /// order they were logged, without deleted ones. The stream sends again
  /// after every change.
  Stream<List<LoggedFood>> watchDiaryDay(String diaryDay) {
    final query =
        select(foodLogEntryTable).join([
            innerJoin(
              foodTable,
              foodTable.id.equalsExp(foodLogEntryTable.foodId),
            ),
          ])
          ..where(
            foodLogEntryTable.diaryDay.equals(diaryDay) &
                foodLogEntryTable.deleted.not(),
          )
          ..orderBy([
            OrderingTerm.asc(foodLogEntryTable.loggedAt),
            OrderingTerm.asc(foodLogEntryTable.id),
          ]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          LoggedFood(
            entry: row.readTable(foodLogEntryTable),
            food: row.readTable(foodTable),
          ),
      ],
    );
  }

  /// The amount [foodId] was last logged with: that of its newest entry
  /// that isn't deleted, ordered as [watchRecentFoods] does. Null when it
  /// has none.
  Future<EntryAmount?> lastAmount(String foodId) async {
    final entry =
        await (select(foodLogEntryTable)
              ..where((row) => row.foodId.equals(foodId) & row.deleted.not())
              ..orderBy([
                (row) => OrderingTerm.desc(row.loggedAt),
                (row) => OrderingTerm.desc(row.id),
              ])
              ..limit(1))
            .getSingleOrNull();
    return entry?.amount;
  }

  /// The 20 foods logged most recently, newest first, each with the amount
  /// and calories (in tenths) it was last logged with. Deleted entries
  /// don't count, and deleted foods don't show.
  ///
  /// Like the diary, entries logged in the same second are ordered by ID,
  /// which grows with time.
  Stream<List<({Food food, EntryAmount amount, int calories})>>
  watchRecentFoods() =>
      customSelect(
        'SELECT foods.*, latest.grams, latest.unit, latest.unit_count, '
        'latest.unit_grams, latest.calories '
        'FROM ('
        'SELECT food_id, id, grams, unit, unit_count, unit_grams, calories, '
        'logged_at, '
        'ROW_NUMBER() OVER ('
        'PARTITION BY food_id ORDER BY logged_at DESC, id DESC'
        ') AS newest '
        'FROM food_log_entries WHERE NOT deleted'
        ') AS latest '
        'JOIN foods ON foods.id = latest.food_id '
        'WHERE latest.newest = 1 AND NOT foods.deleted '
        'ORDER BY latest.logged_at DESC, latest.id DESC '
        'LIMIT 20',
        readsFrom: {foodTable, foodLogEntryTable},
      ).watch().map(
        (rows) => [
          for (final row in rows)
            (
              food: foodTable.map(row.data),
              amount: EntryAmount.stored(
                grams: row.read<int>('grams'),
                unit: row.read<String?>('unit'),
                count: row.read<int?>('unit_count'),
                unitGrams: row.read<int?>('unit_grams'),
              ),
              calories: row.read<int>('calories'),
            ),
        ],
      );
}
