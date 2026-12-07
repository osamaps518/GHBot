import 'package:drift/drift.dart';

import 'entry.dart';
import 'meal.dart';

/// The trainee's diary entries. They are saved here first and the diary
/// reads only from here (decision 32). Grams and all values are whole
/// tenths, except the unit fields.
///
/// The diary reads one day at a time, so `diary_day` has an index.
@UseRowClass(FoodLogEntry, constructor: 'fromColumns')
@TableIndex(name: 'food_log_entries_diary_day', columns: {#diaryDay})
class FoodLogEntryTable extends Table {
  @override
  String get tableName => 'food_log_entries';

  TextColumn get id => text()();
  TextColumn get foodId => text()();
  TextColumn get meal => textEnum<Meal>()();
  TextColumn get mealName => text().nullable()();

  /// `YYYY-MM-DD` text (decision 34).
  TextColumn get diaryDay => text()();
  IntColumn get grams => integer()();

  /// A unit code, or null when logged in grams. [unitCount] and [unitGrams]
  /// are set when this is, and null when it isn't.
  TextColumn get unit => text().nullable()();

  /// How many units, in hundredths: 2.5 cups is 250.
  IntColumn get unitCount => integer().nullable().named('unit_count')();

  /// Grams per unit when logged, in thousandths: 245 g is 245000.
  IntColumn get unitGrams => integer().nullable().named('unit_grams')();
  IntColumn get caloriesPer100g => integer().named('calories_per_100g')();
  IntColumn get proteinPer100g => integer().named('protein_per_100g')();
  IntColumn get carbsPer100g => integer().named('carbs_per_100g')();
  IntColumn get fatPer100g => integer().named('fat_per_100g')();
  IntColumn get calories => integer()();
  IntColumn get protein => integer()();
  IntColumn get carbs => integer()();
  IntColumn get fat => integer()();

  /// A point in time, stored in UTC.
  DateTimeColumn get loggedAt => dateTime()();

  /// 1 when logged, plus 1 on every change and on delete.
  IntColumn get revision => integer().withDefault(const Constant(1))();

  /// The last revision the server confirmed, 0 if never.
  IntColumn get sentRevision => integer().withDefault(const Constant(0))();

  /// Kept, hidden from the diary, until the server confirms the delete.
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  /// The server refused the row itself; it isn't sent again until changed.
  BoolColumn get refused => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
