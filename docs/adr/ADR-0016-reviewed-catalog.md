# ADR-0016 · Catalog changes go through review before reaching users

Accepted 2026-11-18 (#53).

Keep curated inputs in version control so reviewers can inspect nutrition
changes and reproduce a load. A scheduled refetch could silently change
values. An explicit, repeatable load separates catalog releases from schema
migrations.

Maintainers must run the load. Removing a source row leaves the stored food
in place. Check the [seed instructions](../../backend/seed/README.md) and
[loader tests](../../backend/tests/test_foods_seed.py) before publishing data.
