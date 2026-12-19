# ADR-0019 · The phone calculates diary totals and the server verifies them exactly

Accepted 2026-11-22 (#59). Phone calculation confirmed 2026-11-24 (#59), units added 2026-12-07 (#63).

The diary needs totals offline. Sync must preserve the displayed result.
Both sides agree on half-up rounding to tenths and the server rejects any
difference from the [snapshot](ADR-0011-entry-snapshots.md). This costs
validation in two languages and requires coordinated precision changes.

Binary floats can disagree at ties. Python's `round(0.15, 1)` gives 0.1.
A tolerance would admit different totals. The contract leaves representation
free. Dart uses scaled integers and Python uses Decimal. Positive unit counts
allow two decimals and grams per unit three so densities survive conversion.

Compare the [worked examples](../design/diary.md#worked-examples) with
[phone tests](../../mobile/test/food_log_rules_test.dart) and
[server validation](../../backend/src/ghbot/food_log/schemas.py).
