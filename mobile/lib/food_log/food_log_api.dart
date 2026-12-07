import 'package:drift/drift.dart';

import '../auth/auth_session.dart';
import '../core/api_failure.dart';
import '../core/database.dart';
import '../foods/food.dart';
import 'entry.dart';
import 'meal.dart';

/// Sends diary entries to the server, brings down what changed there, and
/// stores what it answers (decision 31).
class FoodLogApi {
  const FoodLogApi(this._session);

  final AuthSession _session;

  /// Sends [entry] as it is now, and stores the server's answer in
  /// [database]. Throws an `ApiFailure` when the call should be tried again:
  /// any failure but a refusal.
  ///
  /// A deleted entry is sent as a `DELETE`, even one never sent (decision
  /// 31). Once the server confirms, the row leaves the phone.
  ///
  /// The answer is the copy the server kept: the phone takes it, marked
  /// sent, even at the revision sent (decision 31), or removes the row when
  /// it is deleted. Either way, only if the entry is still the revision
  /// sent: a newer change waits for the next send. A kept copy whose food
  /// isn't on the phone stays out of the diary until a pull brings the food.
  ///
  /// A 422 or 409 is the server refusing the row itself: the entry is
  /// marked refused and isn't sent again until the trainee changes it. A
  /// refused `DELETE` leaves the phone as a confirmed one does (decision 31).
  Future<void> send(AppDatabase database, FoodLogEntry entry) async {
    final table = database.foodLogEntryTable;
    Expression<bool> unchanged($FoodLogEntryTableTable row) =>
        row.id.equals(entry.id) & row.revision.equals(entry.revision);
    final path = '/me/food-log/entries/${entry.id}';
    final _KeptEntry kept;
    try {
      kept = entry.deleted
          ? await _session.delete(path, _KeptEntry.fromJson)
          : await _session.put(path, _json(entry), _KeptEntry.fromJson);
    } on ApiFailure catch (failure) {
      if (failure case ValidationFailure() || ServerFailure(statusCode: 409)) {
        if (entry.deleted) {
          await (database.delete(table)..where(unchanged)).go();
        } else {
          await (database.update(table)..where(unchanged)).write(
            const FoodLogEntryTableCompanion(refused: Value(true)),
          );
        }
        return;
      }
      rethrow;
    }
    if (kept.deleted) {
      await (database.delete(table)..where(unchanged)).go();
    } else {
      await (database.update(table)..where(unchanged)).write(kept.columns!);
    }
  }

  /// Brings down what changed on the server since the last pull, and stores
  /// it in [database] with the new marker in one transaction: a pull that is
  /// interrupted keeps the old marker, so the next one asks again. Throws an
  /// `ApiFailure` when the call should be tried again. Makes no call when a
  /// user other than [userId] signed in while it read the marker, and stores
  /// nothing when one signed in during the call.
  ///
  /// With no marker stored, the pull asks for everything.
  ///
  /// Pulled foods replace the phone's copies. A pulled entry replaces the
  /// phone's copy, marked sent, unless that has a change the server hasn't
  /// confirmed, refused or not: the trainee's edits and deletes wait for the
  /// next send. A pulled deleted entry leaves the phone even then
  /// (decision 31).
  Future<void> pull(AppDatabase database, String userId) async {
    final marker =
        (await database.select(database.pullMarkerTable).getSingleOrNull())
            ?.marker;
    if (_session.userId != userId) return;
    final changes = (await _session.get(
      Uri(
        path: '/me/food-log/changes',
        queryParameters: marker == null ? null : {'since': marker},
      ).toString(),
      _Changes.fromJson,
    ))!;
    if (_session.userId != userId) return;
    final table = database.foodLogEntryTable;
    await database.transaction(() async {
      for (final food in changes.foods) {
        await database.storeFood(food);
      }
      for (final pulled in changes.entries) {
        Expression<bool> pulledRow($FoodLogEntryTableTable row) =>
            row.id.equals(pulled.id);
        if (pulled.deleted) {
          await (database.delete(table)..where(pulledRow)).go();
          continue;
        }
        final local = await (database.select(
          table,
        )..where(pulledRow)).getSingleOrNull();
        if (local == null) {
          await database
              .into(table)
              .insert(pulled.columns!.copyWith(id: Value(pulled.id)));
        } else if (local.revision <= local.sentRevision &&
            local.revision != pulled.revision) {
          await (database.update(
            table,
          )..where(pulledRow)).write(pulled.columns!);
        }
      }
      await database.delete(database.pullMarkerTable).go();
      await database
          .into(database.pullMarkerTable)
          .insert(PullMarkerTableCompanion.insert(marker: changes.marker));
    });
  }
}

/// The server's answer to a pull.
class _Changes {
  _Changes.fromJson(Map<String, Object?> json)
    : entries = [
        for (final entry in json['entries']! as List)
          _KeptEntry.fromJson(entry as Map<String, Object?>),
      ],
      foods = [
        for (final food in json['foods']! as List)
          Food.fromJson(food as Map<String, Object?>),
      ],
      marker = json['next_marker']! as String;

  final List<_KeptEntry> entries;
  final List<Food> foods;

  /// Sent back with the next pull, as it is.
  final String marker;
}

/// The copy of an entry the server kept, from an answer or a pull.
class _KeptEntry {
  _KeptEntry.fromJson(Map<String, Object?> json)
    : id = json['id'] as String,
      revision = json['revision'] as int,
      deleted = json['deleted'] as bool,
      columns = json['deleted'] as bool ? null : _columns(json);

  final String id;
  final int revision;
  final bool deleted;

  /// The entry's columns as the server has them, marked sent. Null for a
  /// deleted entry, whose values the server doesn't send.
  final FoodLogEntryTableCompanion? columns;

  static FoodLogEntryTableCompanion _columns(Map<String, Object?> json) {
    int tenths(Object? number) => ((number as num) * 10).round();
    int? scaled(Object? number, int factor) =>
        number == null ? null : ((number as num) * factor).round();
    final per100g = json['per_100g'] as Map<String, Object?>;
    final totals = json['totals'] as Map<String, Object?>;
    final revision = json['revision'] as int;
    return FoodLogEntryTableCompanion(
      foodId: Value(json['food_id'] as String),
      meal: Value(Meal.values.byName(json['meal'] as String)),
      mealName: Value(json['meal_name'] as String?),
      diaryDay: Value(json['diary_day'] as String),
      grams: Value(tenths(json['grams'])),
      unit: Value(json['unit'] as String?),
      unitCount: Value(scaled(json['unit_count'], 100)),
      unitGrams: Value(scaled(json['unit_grams'], 1000)),
      caloriesPer100g: Value(tenths(per100g['calories'])),
      proteinPer100g: Value(tenths(per100g['protein'])),
      carbsPer100g: Value(tenths(per100g['carbs'])),
      fatPer100g: Value(tenths(per100g['fat'])),
      calories: Value(tenths(totals['calories'])),
      protein: Value(tenths(totals['protein'])),
      carbs: Value(tenths(totals['carbs'])),
      fat: Value(tenths(totals['fat'])),
      loggedAt: Value(DateTime.parse(json['logged_at'] as String).toUtc()),
      revision: Value(revision),
      sentRevision: Value(revision),
    );
  }
}

/// [entry] as the server reads it: grams and values as plain numbers with
/// 1 decimal (decision 30), the unit's count with 2 and its grams with 3.
/// An entry in grams sends null for all three unit fields.
Map<String, Object?> _json(FoodLogEntry entry) {
  Map<String, double> nutrients(Nutrients values) => {
    'calories': values.calories / 10,
    'protein': values.protein / 10,
    'carbs': values.carbs / 10,
    'fat': values.fat / 10,
  };
  double? divided(int? number, int divisor) =>
      number == null ? null : number / divisor;
  return {
    'revision': entry.revision,
    'food_id': entry.foodId,
    'meal': entry.meal.name,
    'meal_name': entry.mealName,
    'diary_day': entry.diaryDay,
    'grams': entry.grams / 10,
    'unit': entry.unit,
    'unit_count': divided(entry.unitCount, 100),
    'unit_grams': divided(entry.unitGrams, 1000),
    'logged_at': entry.loggedAt.toUtc().toIso8601String(),
    'per_100g': nutrients(entry.per100g),
    'totals': nutrients(entry.totals),
  };
}
