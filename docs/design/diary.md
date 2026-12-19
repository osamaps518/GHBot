# The diary

## Log a meal

[DiaryScreen](../../mobile/lib/food_log/diary_screen.dart) opens on the phone's
current diary day. Before 04:00 local time use the previous calendar date,
including across daylight saving changes. Past days reach back to account
creation in local time, capped at today if the clock is wrong. Logging uses
the displayed YYYY-MM-DD and records the actual UTC instant separately
([ADR-0022](../adr/ADR-0022-diary-day.md)). Day start has no setting yet.

Choose breakfast, lunch, dinner or an extra meal. Only an extra takes a
name, required and nonblank with 1–40 characters and no NUL. Choose a
[food](foods.md) and amount. [AppDatabase.logEntry](../../mobile/lib/core/database.dart)
rereads a stored own food, refuses to log a deleted one and saves the food
and UUIDv7 entry together. The diary watches local rows joined to foods.
It can show a meal before [sync](sync.md) succeeds
([ADR-0021](../adr/ADR-0021-local-diary.md)).

## Starting amount

[`food_log/entry.dart::startAmount`](../../mobile/lib/food_log/entry.dart) uses the newest live
entry, so pulling history also restores preferences without a second table.

| Selection | Starting value using today's weights |
|---|---|
| Recently logged | Last unit and count or last grams |
| Other previously logged food | Last unit at 1, or 100 for grams or ml |
| First use or unit no longer available | First offered food unit at 1, otherwise 100 g |

[AmountInputController](../../mobile/lib/food_log/amount_input.dart) lists
the [25 unit codes](../../backend/seed/README.md) in app order because JSONB
key order is unreliable. Grams follow, then ml when density is positive.
Density alone still starts at 100 g. Using 1 g/ml for every liquid would
misstate milk and vanilla extract. Steps are half a unit, 10 g or 10 ml.
Invalid steps are disabled. A heavier replacement unit can make a previous
count invalid, so validate again before saving.

Arabic uses the singular after the number (`2 ملعقة كبيرة · 60 غ`) and
Modern Standard Arabic names for regional measures. English pluralizes
except at exactly 1. See [unit labels](../../mobile/test/unit_names_test.dart)
and [amount tests](../../mobile/test/amount_test.dart).

## Worked examples

JSON carries numbers. The API rounds source nutrients per 100 g and food
unit weights half up to one decimal, density to three. Protein 2.75 and fat
0.15 arrive as 2.8 and 0.2. The entry either uses grams alone or supplies
`unit`, `unit_count` and `unit_grams` together. Counts and unit weights
must be positive. The latter can preserve three decimals for ml.

| Value | Stored as | Example |
|---|---|---|
| grams | tenths | 490 g is 4900 |
| a count | hundredths | 2.5 cups is 250 |
| grams per unit, density | thousandths | 245 g is 245000, 1.031 g/ml is 1031 |

An entry's grams from a unit are `(count × unit_grams + 5000) div 10000` tenths.

| Unit | Count | Grams per unit | Grams |
|---|---|---|---|
| cup | 2 | 245 | 490.0 |
| tablespoon | 0.5 | 16.7 | 8.4 (8.35, a tie, goes up) |
| ml | 250 | 1.031 | 257.8 (257.75) |
| piece | 1.25 | 123 | 153.8 (153.75) |
| ml | 0.01 | 0.998 | 0.0, refused because grams must be above 0 |

In that formula the inputs are scaled integers. Grams after rounding must
be above zero and at most 5000. The API has no separate count or weight
ceiling. For example 5500 ml of vanilla extract at 0.879 g/ml gives
4834.5 g. The phone accepts up to seven integer digits for typed counts.

The snapshot allows 0–900 kcal and 0–100 g per macro per 100 g. Multiply
each value by grams and divide by 100, rounding half up to a tenth.
In phone integers, `total_tenths = (value_tenths × grams_tenths + 500) div 1000`.
[`food_log/schemas.py::EntryBody`](../../backend/src/ghbot/food_log/schemas.py) checks both conversions
exactly ([ADR-0019](../adr/ADR-0019-exact-totals.md)). Sum stored tenths
before rounding each daily figure half up to a whole number for display.

Per 100 g, cooked white rice has 130.0 kcal, 2.7 g protein, 28.2 g
carbs and 0.3 g fat. Olive oil has 884.0 kcal, 0 protein, 0 carbs and
100.0 g fat.

| Entry | Calories | Protein | Carbs | Fat | What it shows |
|---|---|---|---|---|---|
| Rice, 150 g | 195.0 | 4.1 | 42.3 | 0.5 | ties at 4.05 → 4.1, 0.45 → 0.5 |
| Oil, 12.3 g | 108.7 | 0.0 | 0.0 | 12.3 | fractional grams (108.732) |
| Rice, 2.5 g | 3.3 | 0.1 | 0.7 | 0.0 | fractional grams and a tie (3.25 → 3.3), 0.0075 → 0.0 |
| Day: rice 150 g + oil 12.3 g | 303.7 → shows 304 | 4.1 → 4 | 42.3 → 42 | 12.8 → 13 | day totals add stored totals, then round for display |

Check [food log rules](../../mobile/test/food_log_rules_test.dart) against
[server tests](../../backend/tests/test_food_log.py).

## Edit, move or delete

[EntryEditScreen](../../mobile/lib/food_log/entry_edit_screen.dart) keeps
the entry's nutrient snapshot. Changing count uses the original weight.
Another unit uses its current weight. Returning to the original restores
its count and weight even if the catalog lost that unit
([ADR-0011](../adr/ADR-0011-entry-snapshots.md)).

Save applies amount and day changes in one transaction. Moving preserves
meal, extra name and logging time. Changes advance revision and clear
refusal. Confirming deletion hides the entry until sync removes the row.
Deleting the food instead leaves history visible. See
[diary tests](../../mobile/test/diary_test.dart).

Upgrading to schema 7 clears the pull marker. Old entries still work in
grams and the full pull repopulates stored foods with units. Otherwise
unchanged foods could remain grams-only until searched again.
See [migration tests](../../mobile/test/drift/app_database/migration_test.dart).
