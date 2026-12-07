import '../core/typed_number.dart';
import '../foods/food.dart';
import 'meal.dart';

/// The hour the diary day starts on the phone's clock: an entry logged
/// before 4:00 belongs to the day before (decision 34).
const dayStartHour = 4;

/// The diary day of [localTime], as `YYYY-MM-DD`.
///
/// The day before is found on the calendar, not by subtracting hours, so a
/// daylight saving change can't move it.
String diaryDayOf(DateTime localTime) {
  final day = localTime.hour < dayStartHour
      ? DateTime.utc(localTime.year, localTime.month, localTime.day - 1)
      : DateTime.utc(localTime.year, localTime.month, localTime.day);
  return dayOfDate(day);
}

/// The calendar day of [date], as `YYYY-MM-DD`, such as a day chosen in
/// the date picker.
String dayOfDate(DateTime date) => DateTime.utc(
  date.year,
  date.month,
  date.day,
).toIso8601String().substring(0, 10);

/// [day] (`YYYY-MM-DD`) moved by [days] on the calendar, back when
/// negative.
String addDays(String day, int days) {
  final date = DateTime.parse(day);
  return dayOfDate(DateTime.utc(date.year, date.month, date.day + days));
}

/// The earliest day the diary goes back to: [accountDay], or [today] when a
/// wrong clock puts the account day after it. Both are `YYYY-MM-DD`.
String firstDiaryDay(String accountDay, String today) =>
    accountDay.compareTo(today) < 0 ? accountDay : today;

/// When the diary day after the one at [localTime] starts.
DateTime nextDayStart(DateTime localTime) {
  final todayStart = DateTime(
    localTime.year,
    localTime.month,
    localTime.day,
    dayStartHour,
  );
  return localTime.isBefore(todayStart)
      ? todayStart
      : DateTime(
          localTime.year,
          localTime.month,
          localTime.day + 1,
          dayStartHour,
        );
}

/// An entry's totals: each value per 100 g × grams ÷ 100, rounded half up
/// to tenths, all in integers (decision 30). [grams] is in tenths.
Nutrients entryTotals(Nutrients per100g, int grams) {
  int total(int valuePer100g) => (valuePer100g * grams + 500) ~/ 1000;
  return Nutrients(
    calories: total(per100g.calories),
    protein: total(per100g.protein),
    carbs: total(per100g.carbs),
    fat: total(per100g.fat),
  );
}

/// Typed grams in tenths, or null unless they are greater than 0, at most
/// 5000 and have at most 1 decimal: the server's rules (#60).
int? parseGrams(String typed) {
  final match = RegExp(r'^(\d{1,6})(?:\.(\d)?0*)?$')
      .firstMatch(westernNumberText(typed));
  if (match == null) return null;
  final tenths = int.parse(match[1]!) * 10 + int.parse(match[2] ?? '0');
  return tenths > 0 && tenths <= 50000 ? tenths : null;
}

/// The grams in [count] hundredths of a unit weighing [unitGrams]
/// thousandths of a gram each, in tenths, rounded half up (decision 30):
/// 2 cups of 245 g is `gramsOf(200, 245000)`, 4900.
int gramsOf(int count, int unitGrams) => (count * unitGrams + 5000) ~/ 10000;

/// A typed count of units in hundredths, or null unless it is greater than 0
/// and has at most 2 decimals: the server's rules.
int? parseCount(String typed) {
  final match = RegExp(r'^(\d{1,6})(?:\.(\d{1,2})?0*)?$')
      .firstMatch(westernNumberText(typed));
  if (match == null) return null;
  final decimals = (match[2] ?? '').padRight(2, '0');
  final hundredths = int.parse(match[1]!) * 100 + int.parse(decimals);
  return hundredths > 0 ? hundredths : null;
}

/// [hundredths] with its decimals only when it has them: 250 is "2.5", 200
/// "2", 205 "2.05".
String formatHundredths(int hundredths) {
  final fraction = (hundredths % 100).toString().padLeft(2, '0');
  return '${hundredths ~/ 100}.$fraction'.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// The amount typed in [typed]: grams when [unit] is null, otherwise a count
/// of [unit] weighing [unitGrams] thousandths of a gram each. Null unless
/// the server would take it: the grams, typed or worked out, must be above
/// 0 and at most 5000.
EntryAmount? parseAmount(String typed, {String? unit, int? unitGrams}) {
  if (unit == null) {
    final grams = parseGrams(typed);
    return grams == null ? null : EntryAmount.grams(grams);
  }
  final count = parseCount(typed);
  if (count == null) return null;
  final amount = EntryAmount.unit(unit, count, unitGrams!);
  return amount.grams > 0 && amount.grams <= 50000 ? amount : null;
}

/// How much was logged: grams alone, or a count of a unit.
class EntryAmount {
  const EntryAmount.grams(this.grams)
    : unit = null,
      count = null,
      unitGrams = null;

  /// [count] hundredths of [unit], each weighing [unitGrams] thousandths of
  /// a gram. The grams follow from them.
  EntryAmount.unit(String this.unit, int this.count, int this.unitGrams)
    : grams = gramsOf(count, unitGrams);

  /// The amount stored in the columns of an entry: [unit], [count] and
  /// [unitGrams] are all set or all null.
  factory EntryAmount.stored({
    required int grams,
    required String? unit,
    required int? count,
    required int? unitGrams,
  }) => unit == null
      ? EntryAmount.grams(grams)
      : EntryAmount.unit(unit, count!, unitGrams!);

  /// A code from [unitCodes], [mlUnit], or null for grams.
  final String? unit;

  /// How many units, in hundredths. Set when [unit] is.
  final int? count;

  /// Grams per unit, in thousandths. Set when [unit] is.
  final int? unitGrams;

  /// The grams logged, in tenths.
  final int grams;

  @override
  bool operator ==(Object other) =>
      other is EntryAmount &&
      other.grams == grams &&
      other.unit == unit &&
      other.count == count &&
      other.unitGrams == unitGrams;

  @override
  int get hashCode => Object.hash(grams, unit, count, unitGrams);
}

/// The amount the amount step opens at for [food] (decision 39). [last] is
/// the amount it was last logged with, if ever; [recent] is whether the
/// trainee chose it from the recently logged foods.
///
/// A recent food starts at the unit and count it was last logged with, and
/// any other food that was logged before at its last unit: 1 for a unit,
/// 100 for ml or grams. A food never logged, or whose last unit it no
/// longer offers (a unit it lost, ml without a density), starts at its
/// first unit at 1, or at 100 g without units. The grams per unit are the
/// food's today. The amount can be one the server refuses, such as an old
/// count at a heavier unit: the screen shows that as an error.
EntryAmount startAmount(Food food, {EntryAmount? last, required bool recent}) {
  final unit = last?.unit;
  final unitGrams = unit == mlUnit ? food.density : food.units[unit];
  if (last == null || (unit != null && unitGrams == null)) {
    return switch (food.orderedUnits) {
      [(final code, final grams), ...] => EntryAmount.unit(code, 100, grams),
      _ => const EntryAmount.grams(1000),
    };
  }
  if (unit == null) {
    return recent ? last : const EntryAmount.grams(1000);
  }
  final count = recent ? last.count! : (unit == mlUnit ? 10000 : 100);
  return EntryAmount.unit(unit, count, unitGrams!);
}

/// Whether the server would accept an entry with these values (#60). The
/// phone checks before every save (decision 31). Grams and totals are in
/// tenths. A unit must be one the app has a name for, with a count and a
/// weight per unit that are positive; its grams always follow from them.
bool passesServerChecks({
  required Meal meal,
  required String? mealName,
  required EntryAmount amount,
  required Nutrients per100g,
  required Nutrients totals,
}) {
  bool inRange(int value, int max) => value >= 0 && value <= max;
  final nameFits = meal == Meal.extra
      ? mealName != null &&
            mealName.runes.length <= 40 &&
            mealName.trim().isNotEmpty &&
            !mealName.contains('\u0000')
      : mealName == null;
  final grams = amount.grams;
  final unit = amount.unit;
  final expected = entryTotals(per100g, grams);
  return (unit == null ||
          ((unit == mlUnit || unitCodes.contains(unit)) &&
              amount.count! >= 1 &&
              amount.unitGrams! >= 1)) &&
      grams > 0 &&
      grams <= 50000 &&
      inRange(per100g.calories, 9000) &&
      inRange(per100g.protein, 1000) &&
      inRange(per100g.carbs, 1000) &&
      inRange(per100g.fat, 1000) &&
      nameFits &&
      totals.calories == expected.calories &&
      totals.protein == expected.protein &&
      totals.carbs == expected.carbs &&
      totals.fat == expected.fat;
}

/// One food logged into a meal, with the values it was logged with
/// (decision 21). [grams] and all values are in tenths.
class FoodLogEntry {
  const FoodLogEntry({
    required this.id,
    required this.foodId,
    required this.meal,
    required this.mealName,
    required this.diaryDay,
    required this.grams,
    required this.per100g,
    required this.totals,
    required this.loggedAt,
    this.unit,
    this.unitCount,
    this.unitGrams,
    this.revision = 1,
    this.sentRevision = 0,
    this.deleted = false,
    this.refused = false,
  });

  /// Builds an entry from a `food_log_entries` row.
  FoodLogEntry.fromColumns({
    required this.id,
    required this.foodId,
    required this.meal,
    required this.mealName,
    required this.diaryDay,
    required this.grams,
    required this.unit,
    required this.unitCount,
    required this.unitGrams,
    required int caloriesPer100g,
    required int proteinPer100g,
    required int carbsPer100g,
    required int fatPer100g,
    required int calories,
    required int protein,
    required int carbs,
    required int fat,
    required this.loggedAt,
    required this.revision,
    required this.sentRevision,
    required this.deleted,
    required this.refused,
  }) : per100g = Nutrients(
         calories: caloriesPer100g,
         protein: proteinPer100g,
         carbs: carbsPer100g,
         fat: fatPer100g,
       ),
       totals = Nutrients(
         calories: calories,
         protein: protein,
         carbs: carbs,
         fat: fat,
       );

  final String id;
  final String foodId;
  final Meal meal;

  /// Set only for [Meal.extra].
  final String? mealName;

  /// `YYYY-MM-DD`, from [diaryDayOf].
  final String diaryDay;
  final int grams;

  /// A unit code, or null when logged in grams. This and the two below are
  /// all set or all null.
  final String? unit;

  /// How many units, in hundredths.
  final int? unitCount;

  /// Grams per unit when logged, in thousandths.
  final int? unitGrams;
  final Nutrients per100g;
  final Nutrients totals;
  final DateTime loggedAt;

  /// 1 when logged, plus 1 on every change and on delete.
  final int revision;

  /// The last revision the server confirmed, 0 if never.
  final int sentRevision;
  final bool deleted;

  /// The server refused this row; it waits for the trainee to change or
  /// delete it.
  final bool refused;

  /// What was logged: [grams], or a count of [unit].
  EntryAmount get amount => EntryAmount.stored(
    grams: grams,
    unit: unit,
    count: unitCount,
    unitGrams: unitGrams,
  );

  /// The phone has a change the server hasn't confirmed yet and will send.
  bool get unsent => revision > sentRevision && !refused;
}

/// An entry and its food, as the diary shows them.
class LoggedFood {
  const LoggedFood({required this.entry, required this.food});

  final FoodLogEntry entry;
  final Food food;
}
