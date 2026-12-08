import 'dart:convert';

import 'package:drift/drift.dart';

import 'food.dart';

/// The foods the trainee has logged, so they can be logged again without a
/// connection (decision 20), and the trainee's own foods. Values per 100 g
/// are whole tenths.
@UseRowClass(Food, constructor: 'fromColumns')
class FoodTable extends Table {
  @override
  String get tableName => 'foods';

  TextColumn get id => text()();
  TextColumn get nameAr => text().nullable()();
  TextColumn get nameEn => text().nullable()();
  IntColumn get caloriesPer100g => integer().named('calories_per_100g')();
  IntColumn get proteinPer100g => integer().named('protein_per_100g')();
  IntColumn get carbsPer100g => integer().named('carbs_per_100g')();
  IntColumn get fatPer100g => integer().named('fat_per_100g')();

  /// Grams per unit in thousandths, by unit code, as JSON: `{"cup":245000}`.
  TextColumn get units =>
      text().map(const UnitsConverter()).withDefault(const Constant('{}'))();

  /// Grams per millilitre in thousandths, or null.
  IntColumn get density => integer().nullable()();

  /// The trainee's own food, which only they see (#65).
  BoolColumn get own => boolean().withDefault(const Constant(false))();
  TextColumn get barcode => text().nullable()();

  /// The server's revision for a catalog food, which is 0. An own food made
  /// on the phone starts at 1 (decision 31).
  IntColumn get revision => integer().withDefault(const Constant(0))();

  /// The last revision the server confirmed, 0 if never.
  IntColumn get sentRevision => integer().withDefault(const Constant(0))();

  /// The server refused the row itself; it isn't sent again until changed.
  BoolColumn get refused => boolean().withDefault(const Constant(false))();

  /// The trainee deleted this own food, or the server says so. The row stays
  /// for the diary, which reads the name from it; it is never cleared
  /// (decision 31).
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Stores a food's units as JSON text.
class UnitsConverter extends TypeConverter<Map<String, int>, String> {
  const UnitsConverter();

  @override
  Map<String, int> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as Map<String, Object?>).cast<String, int>();

  @override
  String toSql(Map<String, int> value) => jsonEncode(value);
}
