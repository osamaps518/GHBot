# ADR-0023 · Pull incremental changes with overlapping timestamp windows

Accepted as part of [ADR-0020](ADR-0020-row-revisions.md) on 2026-11-24
(server, #62), extended 2026-11-28 (phone, #62 and own foods, #65).

Take database time before reading and move the next marker back 30 seconds.
A write can get its timestamp before a read and commit afterwards. A strict
cutoff would skip it forever. Overlap trades repeated rows for protection
against short delays. A write invisible beyond that margin can still be missed.

## What belongs in one response?

Include the food behind every returned entry even when unchanged. Otherwise
a phone missing that food hides the entry. This avoids a separate lookup by
ID, a second request per pull or repeating a full pull to repair a missing
food. Include changed own foods even without entries so reinstall restores
them. The broader query can scan all trainees' foods.

We accept an unpaginated full restore. At 15 entries a day for three years
the original estimate was about 16,000 rows, a few MB. Review the
[query measurements](../design/sync.md#cost-and-limits) around 100,000
food rows or above roughly 20 ms per pull. Check write-to-commit times as
seed batches grow. [Server tests](../../backend/tests/test_food_log.py)
cover marker boundaries and returned foods.
