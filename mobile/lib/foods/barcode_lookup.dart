import '../core/api_failure.dart';
import '../core/database.dart';
import 'food.dart';
import 'foods_api.dart';

/// What looking up a scanned barcode came to.
sealed class BarcodeLookup {
  const BarcodeLookup();
}

/// A food has the barcode.
final class BarcodeFound extends BarcodeLookup {
  const BarcodeFound(this.food);

  final Food food;
}

/// The phone and the server both answered, and no food has the barcode.
final class BarcodeNotFound extends BarcodeLookup {
  const BarcodeNotFound();
}

/// The phone has no food with the barcode, and the server couldn't be asked:
/// no connection, or an answer the app can't use.
final class BarcodeLookupFailed extends BarcodeLookup {
  const BarcodeLookupFailed();
}

/// Looks for the food with barcode [code]: first among the foods on the
/// phone, and only if none has it, on the server, so a food on the phone
/// never costs a call, even online (decision 40). A food the server finds
/// that the phone has deleted counts as not found: the server may not have
/// the delete yet (decision 31).
Future<BarcodeLookup> lookUpBarcode(
  String code, {
  required AppDatabase database,
  required FoodsApi foodsApi,
}) async {
  final stored = await database.findStoredFoodByBarcode(code);
  if (stored != null) return BarcodeFound(stored);
  try {
    final food = await foodsApi.findByBarcode(code);
    if (food == null || (await database.deletedFoodIds()).contains(food.id)) {
      return const BarcodeNotFound();
    }
    return BarcodeFound(food);
  } on ApiFailure {
    return const BarcodeLookupFailed();
  }
}
