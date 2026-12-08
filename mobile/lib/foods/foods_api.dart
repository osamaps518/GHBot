import 'package:drift/drift.dart';

import '../auth/auth_session.dart';
import '../core/api_failure.dart';
import '../core/database.dart';
import 'food.dart';

class FoodsApi {
  const FoodsApi(this._session);

  final AuthSession _session;

  /// The server's best matches for [query], in Arabic or English
  /// (decision 29).
  Future<List<Food>> search(String query) => _session.getList(
    '/foods?q=${Uri.encodeQueryComponent(query)}',
    Food.fromJson,
  );

  /// The food the server finds for the barcode [code] (8 to 14 digits), or
  /// null when it has none (decision 40).
  Future<Food?> findByBarcode(String code) =>
      _session.get('/foods/barcode/$code', Food.fromJson, absentOn404: true);

  /// Sends the own food [food] as it is now, and stores the server's
  /// answer in [database], by the rules entries follow (decision 31).
  /// Throws an `ApiFailure` when the call should be tried again: any
  /// failure but a refusal.
  ///
  /// An answer that says the food is deleted is stored as a pulled delete
  /// is, whatever the phone did meanwhile: the delete wins and nothing is
  /// left to send. Otherwise the answer is the copy the server kept: the
  /// phone takes it, marked sent, even at the revision sent, but only if
  /// the food is still the revision sent. If the trainee changed or deleted
  /// it meanwhile, the phone keeps its own copy and only marks the revision
  /// sent as sent, never lowering what is marked, so the newer change still
  /// goes and a delete is not mistaken for a food the server never had. A
  /// 422 or 409 is the server refusing the food itself: it is marked
  /// refused and isn't sent again until the trainee changes it, but only
  /// if the food is still the revision sent. An answer that never arrives
  /// leaves the food unsent, and it is sent again.
  ///
  /// A food deleted before it ever reached the server is sent as it was
  /// before the delete, one revision lower, so its entries are accepted;
  /// the phone then only marks that revision sent and keeps its own row,
  /// whose delete is still to be sent ([sendDelete]).
  Future<void> send(AppDatabase database, Food food) async {
    final table = database.foodTable;
    Expression<bool> unchanged($FoodTableTable row) =>
        row.id.equals(food.id) & row.revision.equals(food.revision);
    final revision = food.deleted ? food.revision - 1 : food.revision;
    final Food kept;
    try {
      kept = await _session.put(
        '/me/foods/${food.id}',
        _json(food, revision),
        Food.fromJson,
      );
    } on ApiFailure catch (failure) {
      if (failure case ValidationFailure() || ServerFailure(statusCode: 409)) {
        await (database.update(table)..where(unchanged)).write(
          const FoodTableCompanion(refused: Value(true)),
        );
        return;
      }
      rethrow;
    }
    if (kept.deleted) {
      await database.storeFood(kept);
      return;
    }
    if (!food.deleted) {
      final replaced = await (database.update(
        table,
      )..where(unchanged)).write(foodRow(kept));
      if (replaced > 0) return;
    }
    await (database.update(table)..where(
          (row) =>
              row.id.equals(food.id) &
              row.sentRevision.isSmallerThanValue(revision) &
              row.revision.isBiggerThanValue(revision),
        ))
        .write(FoodTableCompanion(sentRevision: Value(revision)));
  }

  /// Sends the delete of the own food [food] and, once the server has it,
  /// marks it sent at the revision the delete had. A 404 (the server never
  /// had the food: it was refused) or a 409 counts as the server having it;
  /// the food then stays deleted on the phone (decision 31). Throws an
  /// `ApiFailure` for any other failure, to be tried again. A newer change
  /// than the one sent isn't marked sent.
  Future<void> sendDelete(AppDatabase database, Food food) async {
    try {
      await _session.deleteWithoutAnswer('/me/foods/${food.id}');
    } on ApiFailure catch (failure) {
      if (failure is! ServerFailure ||
          (failure.statusCode != 404 && failure.statusCode != 409)) {
        rethrow;
      }
    }
    await (database.update(database.foodTable)..where(
          (row) => row.id.equals(food.id) & row.revision.equals(food.revision),
        ))
        .write(FoodTableCompanion(sentRevision: Value(food.revision)));
  }
}

/// [food] as the server reads it, at [revision]: values as plain numbers
/// with 1 decimal (decision 30).
Map<String, Object?> _json(Food food, int revision) => {
  'revision': revision,
  'name_ar': food.nameAr,
  'name_en': food.nameEn,
  'calories': food.per100g.calories / 10,
  'protein': food.per100g.protein / 10,
  'carbs': food.per100g.carbs / 10,
  'fat': food.per100g.fat / 10,
  'barcode': food.barcode,
};
