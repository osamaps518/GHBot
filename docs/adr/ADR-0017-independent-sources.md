# ADR-0017 · Keep Open Food Facts data independent of other food sources

Accepted 2026-11-18 (#50).

Keep Open Food Facts products independently usable and offer the complete
curated CSV publicly. Our interpretation limits share-alike to that part
of the collection while sources stay independent. A separate SQL table
alone would give no such assurance.

We forgo filling missing values from other datasets and never publish
trainees' private foods. Stop and reassess before combining sources or
adding API clients. Compare the [seed notices](../../backend/seed/README.md)
with the [license analysis and beta condition](../food-data-licenses.md).
