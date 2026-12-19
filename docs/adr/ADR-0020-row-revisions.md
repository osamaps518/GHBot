# ADR-0020 · Synchronize row revisions instead of queuing every change

Accepted 2026-11-22 (#60). Extended Nov 24 (#62), Nov 25 (#61) and Nov 28 (#62 and #65).

A phone assigns IDs and sends the latest state of each row. A higher revision
wins on an active row, the first writer wins ties and deletion is final.
This makes retries safe after a lost reply. It also means two phones can
lose one of two independent edits. A revision orders edits on one copy only.

## Why return the stored row?

Two phones can both advance revision 1 to 2. A success code alone would
let both mark different values confirmed. A PUT returns what the server
kept even when it ignored the write. Checking owner and revision in the
write itself closes the race between checking access and updating the row.

A queue would retain intermediate edits at the cost of another table and
more replay logic for a design aimed at one phone per trainee. Self-hosted
PowerSync would add a service, duplicate access rules and force a hosting
choice. We accept [delayed backup](ADR-0021-local-diary.md) and explicit
refusal state. Revisit before promising concurrent editing across devices.

See [send order and conflicts](../design/sync.md), including the
[own-food deletion change](https://github.com/osamaps518/GHBot/pull/114).
[Runner tests](../../mobile/test/sync_runner_test.dart) lose replies at each
step. [ADR-0023](ADR-0023-pull-windows.md) covers discovering remote writes.
