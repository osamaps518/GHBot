# Catalog food seed files

Add reviewed CSV files here, one per source: `usda.csv`,
`open_food_facts.csv`, or `regional.csv`. Do not add `trainee.csv`.

Use this header, in order:

```csv
source_id,name_ar,name_en,other_names,calories,protein,carbs,fat,units,density,barcode
```

`source_id` is the source's stable row ID: a USDA FDC ID, an Open Food Facts
code, or our slug for a regional dish. `name_ar` is required. `name_en`,
`other_names`, `units`, `density`, and `barcode` may be empty. `barcode` is text,
so keep leading zeros. `other_names` separates names with `|`.

Nutrition numbers are per 100 g. `calories`, `protein`, `carbs`, and `fat` are
required nonnegative finite numbers; `density`, when present, is grams per ml.
`units` maps a code to grams using `|`, for example `cup=240|piece=50`.
Accepted codes are `piece`, `piece_small`, `piece_medium`, `piece_large`,
`slice`, `cup`, `glass`, `small_cup`, `tablespoon`, `teaspoon`, `serving`,
`plate`, `bowl`, `ladle`, `loaf`, `sandwich`, `skewer`, `handful`, `scoop`,
`bar`, `packet`, `can`, `bottle`, `clove`, and `bunch`.
Unit weights must also be nonnegative finite numbers. Empty cells
mean no value or, for lists and maps, an empty collection.

Run `uv run python -m ghbot.foods.seed` from `backend/` after a CSV change.
The command refuses invalid rows with their file and line number, writes all
files in one transaction, updates changed catalog rows, and leaves removed
rows in the table. CSV changes should be reviewed in a pull request.

## usda.csv

Contains generic foods from [USDA FoodData Central](https://fdc.nal.usda.gov/),
[SR Legacy, April 2018 release](https://fdc.nal.usda.gov/download-datasets/).
USDA publishes these data under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/).

U.S. Department of Agriculture, Agricultural Research Service.
FoodData Central, 2019. fdc.nal.usda.gov.

Vegetable piece weights use U.S. sizes (a cucumber is 301 g). See #107.

## regional.csv

The regional dishes are drafts until an expert advisor approves them in the
app ([#79](https://github.com/osamaps518/GHBot/issues/79)).

- Hoteit et al. (2021), *F1000Research* 10:12 (Lebanese University / WHO).
  The article is CC BY 4.0. The OSF data are CC0.
  [OSF dataset](https://doi.org/10.17605/OSF.IO/QKFN8)
- Abou Jaoude et al. (2010), *Dairy Science & Technology* 90:699 (American
  University of Beirut), for labaneh and akkawi cheese.
- Abu-Alruz (2023), *Current Research in Nutrition and Food Science* 11(1)
  (Mutah University), for salted nabulsi cheese.
- USDA FoodData Central survey foods (FNDDS 2021–2023, October 31, 2024 release).
- Dishes calculated from cookbook recipes use USDA SR Legacy ingredient values.

See [regional_sources/](regional_sources/) for each dish's source, recipe
credits, and the ingredients and assumptions used in the calculations.

## regional.csv

The 81 regional dishes are drafts until an expert advisor approves them in the
app ([#79](https://github.com/osamaps518/GHBot/issues/79)).

- Hoteit et al. (2021), *F1000Research* 10:12 (Lebanese University / WHO).
  The study data are CC0. [OSF dataset](https://doi.org/10.17605/OSF.IO/QKFN8)
- Abou Jaoude et al. (2010), *Dairy Science & Technology* 90:699 (American
  University of Beirut), for labaneh and akkawi cheese.
- Abu-Alruz (2023), *Current Research in Nutrition and Food Science* 11(1)
  (Mutah University), for salted nabulsi cheese.
- USDA FoodData Central survey foods (FNDDS 2021–2023, October 31, 2024 release).
- Dishes calculated from cookbook recipes use USDA SR Legacy ingredient values.

See [regional_sources/](regional_sources/) for each dish’s source, recipe
credits, and the ingredients and assumptions used in the calculations.

## open_food_facts.csv

Contains data from Open Food Facts (https://world.openfoodfacts.org), available
under the Open Database License
(https://opendatacommons.org/licenses/odbl/1-0/). Its individual contents are
available under the Database Contents License
(https://opendatacommons.org/licenses/dbcl/1-0/). The repository's MIT license
does not cover this file. Exported on 2026-11-22. The export came with no other
notice.

The file holds only Open Food Facts rows, with no values from another source.
Fix a product here, in this file, never in the database.

Made with the API v2 search, `languages_tags=en:arabic`, for Palestine, Jordan,
Lebanon, Saudi Arabia, the UAE and Egypt. Kept: Arabic letters in
`product_name_ar`; calories, protein, carbs and fat all present; calories ≤ 900,
each macro ≤ 100, their sum ≤ 105; calories within 25% or 20 kcal of 4P + 4C +
9F; an unused 8, 12 or 13 digit barcode. Brands are `other_names`; `serving`
only when given in grams.
