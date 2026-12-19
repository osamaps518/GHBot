# ADR-0006 · Use asynchronous SQLAlchemy for database access

Accepted 2026-10-19 (#5).

Waiting for database I/O should release the request thread. Compared with
synchronous SQLAlchemy, this requires explicit loading. Ordinary attribute
access cannot quietly perform another asynchronous query.

Keep loaded fields after commit to avoid implicit reloads. Each request
gets its own session and writers commit explicitly. Psycopg 3 also supports
synchronous scripts, which favored it over asyncpg.
Review the [engine configuration](../../backend/src/ghbot/main.py),
[session setup](../../backend/src/ghbot/database.py) and
[logging limits](../design/README.md#sensitive-data).
