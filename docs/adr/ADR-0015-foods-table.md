# ADR-0015 · Store catalog and trainee foods in one table

Accepted 2026-11-18 (#53). Refines [ADR-0002](ADR-0002-modular-monolith.md).

One table gives diary entries a single reference, search one query and the
phone one representation. Separate tables would simplify privacy. Instead
database constraints require catalog foods to have no owner and trainee
foods to have an owner and no source ID. Reads must enforce visibility.

Units travel with a food and have no separate queries, so one JSONB map
keeps them together. Check [constraints](../../backend/src/ghbot/foods/models.py)
and [ownership tests](../../backend/tests/test_own_foods.py). Reconsider
the split if sharing or recipes change the ownership model.
