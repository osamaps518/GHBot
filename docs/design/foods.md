# Foods

## Sources and visibility

[One table](../adr/ADR-0015-foods-table.md) holds reviewed catalog inputs
and private trainee foods. [Seed files](../../backend/seed/README.md)
document USDA, regional drafts and Open Food Facts provenance.
[`foods/seed.py::load`](../../backend/src/ghbot/foods/seed.py) checks every file before
writing, commits per source group and updates changed rows by source and
source ID. Removed rows remain. See [review policy](../adr/ADR-0016-reviewed-catalog.md),
[license conditions](../food-data-licenses.md) and
[seed tests](../../backend/tests/test_foods_seed.py).

[visible_foods](../../backend/src/ghbot/foods/application.py) includes
catalog rows and the token owner's rows. Search and barcode exclude
deleted foods. Entry writes and pulls can still reference the owner's
deleted food. The server sets owner and trainee source. A PUT checks
owner and revision atomically. Catalog and foreign IDs return 409 on
change or delete. See [own-food tests](../../backend/tests/test_own_foods.py)
`test_own_food_is_private_in_search_and_pull`,
`test_catalog_and_other_trainees_ids_cannot_be_replaced` and
`test_cannot_delete_catalog_or_another_trainees_food`.

## Search

[FoodSearchScreen](../../mobile/lib/foods/food_search_screen.dart) shows
recent foods before typing. After 300 ms idle it queries the server and
discards stale replies. Arabic and English names reach the same catalog
row. Requiring review in a third language would further limit coverage.
Hebrew names and search move to #25, changing
[Ahmad's answer 9](https://github.com/osamaps518/GHBot/issues/8#issuecomment-6391833695).

The search function lowercases text and applies Unicode NFKC. It removes
Arabic diacritics, Latin accents and tatweel. It maps أ إ آ ٱ to ا,
ة to ه, ى ئ ی to ي, ک to ك, and Arabic-Indic digits to Western digits. It keeps
ء. NFD splits hamza from some letters before marks are removed. This also
turns ؤ into و. #57 did not test ؤ, and no test has shown that this hurts.
One immutable SQL function cleans both stored names and typed text. A stored
generated column combines the cleaned Arabic, English and other names. This
keeps all write paths and old rows consistent without duplicate cleaning code in
Python.

An empty cleaned query yields nothing. Match literal substrings or use
`<%` with threshold 0.5. Rank own foods first, then name prefixes, then
word similarity descending and ID ascending. Return at most 20.
See [ADR-0018](../adr/ADR-0018-trigrams.md) and
[search tests](../../backend/tests/test_foods_search.py)
`test_search_keeps_other_trainees_food_private` and
`test_visible_foods_include_catalog_and_only_the_users_own`.

Matching pending and refused own foods come first locally. Suppress stale
server copies when a newer local edit no longer matches. Remove deleted
IDs even while results are open. On connection failure filter stored
active Arabic and English names by case-insensitive substring, own first.
Other API failures show an error. See [ADR-0010](../adr/ADR-0010-server-search.md)
and [phone search tests](../../mobile/test/food_search_test.dart).

## Own foods

Add from search or a failed scan. Edit or delete from search or amount.
[Phone checks](../../mobile/lib/foods/food.dart) give immediate offline
feedback before [server validation](../../backend/src/ghbot/foods/schemas.py)
at sync (#65, 2026-11-28). A refusal can [block dependent entries](sync.md#conflicts).

An own food needs at least one Arabic or English name, and each name given has
1 to 80 characters and is nonblank with no NUL. Its per-100 g calories are 0–900 and
its protein, carbs and fat 0–100 g each, all with at most one decimal place,
and the three sum to at most 100 g. A barcode, when given, has 8 to 14 ASCII digits.

The checks allow calorie and macro energy to differ. Labels round values,
and fiber and alcohol can add calories the three macros do not show. The ranges
are the ones a diary entry accepts for its per-100 g values, so every own food
the server accepts can be logged.

Both sides count a name's characters as Unicode code points, so 80 emoji fit on
both. The server keeps names as sent and refuses an empty one, so the phone
sends an empty name as none. Where Dart and Python disagree on what a space is,
the phone uses the wider set so it can reject a blank name immediately
instead of leaving the food and its entries waiting.

Compare [rule tests](../../mobile/test/own_food_rules_test.dart) and
[form tests](../../mobile/test/own_food_form_test.dart).

## Barcodes

[Scanning](../../mobile/lib/foods/barcode_scan_screen.dart) from search
opens the amount step on a match (#67, 2026-12-08, [PR #113](https://github.com/osamaps518/GHBot/pull/113)).
Bundling mobile_scanner's default model costs 3–10 MB compared with a
Play Services download but supports Huawei devices without Play Services.
Accept EAN-13, EAN-8, UPC-A and UPC-E with 8–14 digits. Ignore other
formats including QR.

[lookUpBarcode](../../mobile/lib/foods/barcode_lookup.dart) checks active
stored foods first. Even online a local hit ends lookup. On a miss ask
`GET /foods/barcode/{code}`. A locally deleted result counts as missing.
Within each lookup prefer own foods, then largest UUIDv7. Match UPC-A
and its zero-prefixed EAN-13 twin without changing stored codes. Ten
seeded Open Food Facts products have this leading zero. Match UPC-E as
read without expansion.

A miss or failed lookup offers adding the food with its code or searching
by name. Connection recovery requires rescanning. Camera startup or
permission failure offers the same choices without a code. Permission
errors explain where to enable access in settings.
See [lookup](../../mobile/test/barcode_lookup_test.dart),
[scanner](../../mobile/test/barcode_scan_test.dart) and
[server tests](../../backend/tests/test_foods_barcode.py).
