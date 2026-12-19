# ADR-0012 · Store mobile data in SQLite through Drift

Accepted 2026-11-18 (#52).

An unsent entry can be the only copy. SQLite gives relational transactions
and a stable Android file format. [Drift](https://drift.simonbinder.eu/)
checks typed queries, supports migration tests and updates screens when
sync writes. We pay with code generation and committed generated files.

At selection time sqflite meant unchecked SQL strings and no live queries.
It remains the fallback if generation becomes untenable. ObjectBox had a
closed engine and separate sync server. Isar and Hive CE were nonrelational
community forks. Realm SDK retirement in September 2025 ruled it out.
PowerSync and ElectricSQL meant another service and duplicate access rules.

Follow the [schema workflow](../../mobile/README.md#database) and run
[migration tests](../../mobile/test/drift/app_database/migration_test.dart).
