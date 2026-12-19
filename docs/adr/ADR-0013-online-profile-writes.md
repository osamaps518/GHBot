# ADR-0013 · Cache profiles and targets for offline reads and require online writes

Accepted 2026-11-18 (#52).

Show the last server result offline. Wait for a successful online save
before changing the cache. Users can see stale targets and cannot update
them offline, but profile edits are infrequent compared with diary writes.

Queuing saves would need a way to resolve rejected ages or ranges.
Recomputing offline would duplicate formulas and calorie minimums on the
phone. Keep those rules on the server, including when a refresh reports
a missing profile. Check [offline tests](../../mobile/test/offline_test.dart)
and [save behavior](../design/profiles-and-targets.md).
