# ADR-0021 · Save diary entries locally before syncing

Accepted 2026-11-24 (#59).

Meals are logged several times daily, often with poor connectivity.
A transaction stores the entry and food together so live queries can show
the entry immediately and repeat logging works offline.

Waiting for a server response as [profile saves](ADR-0013-online-profile-writes.md)
do would block logging. Instead a phone-generated UUIDv7 supports retries
and each row needs confirmation and refusal state. Losing the phone before
[sync](../design/sync.md) means losing unsent data.
Check [offline restart and restore](../../mobile/test/app_sync_test.dart).
