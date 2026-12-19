# ADR-0004 · Use PostgreSQL as the primary database

Accepted 2026-10-07. Hosting deferred.

Relationships between users, profiles and diary rows call for constraints
and transactions. PostgreSQL leaves us a choice of hosts. Moving requires
a host with our extensions, including [trigram search](ADR-0018-trigrams.md).

The original plan also left room for pgvector instead of a separate vector
store. No coach storage choice follows from that. Confirm schema changes
with the [migration checks](../../backend/README.md#checks).
