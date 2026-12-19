# ADR-0008 · Calculate recommended targets on demand

Accepted 2026-10-26 (#10).

Age changes without a profile edit. Recalculating on each request costs
computation but avoids storing a recommendation that needs invalidation
even when the user does nothing.

Use decimal arithmetic and half-up rounding. Calculate carbohydrates from
rounded protein and fat grams. Compare [the agreed examples](https://github.com/osamaps518/GHBot/issues/8)
with [target tests](../../backend/tests/test_targets.py).
[Custom values and history](../design/profiles-and-targets.md) are stored
separately. Offline recommendations can age until refresh.
