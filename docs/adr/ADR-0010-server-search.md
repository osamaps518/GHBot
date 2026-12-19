# ADR-0010 · Keep catalog search on the server

Accepted 2026-11-18 (#48).

Full search and uncached barcode lookup require a connection. This changes
[Ahmad’s answer 1](https://github.com/osamaps518/GHBot/issues/8#issuecomment-6397389553),
which limited online dependence to the coach. Offline logging covers foods
already on the phone and new own foods. An unfamiliar product may have to wait.

The initial estimate of 1,000 foods under 1 MB made a local copy feasible.
A contains filter would give weaker results. Matching PostgreSQL ranking
would duplicate normalization in Dart without pg_trgm in SQLite. A central
catalog also gives one place to correct values as barcode coverage grows. Looking up unknown
barcodes in Open Food Facts remains [separate work](https://github.com/osamaps518/GHBot/issues/68).

Check [offline behavior](../../mobile/test/offline_test.dart) and
[barcode lookup](../design/foods.md#barcodes).
