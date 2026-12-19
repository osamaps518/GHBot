# ADR-0011 · Diary entries preserve the food data used when they were logged

Accepted 2026-11-18 (#48). Extended to unit weights 2026-12-07 (#63).

Each entry stores its per-100 g values, totals and the weight of any unit
used. Totals alone would make amount edits depend on today's catalog and
leave the server unable to verify the arithmetic. Extra storage buys stable
history, even when a correction would have improved it.

This changes [Ahmad’s answer 3](https://github.com/osamaps518/GHBot/issues/8#issuecomment-6397389553).
The original proposal updated past days and showed a “Corrected” label. Comparing the
snapshot with today's food still allows a future label. No label ships yet.

See [editing an entry](../design/diary.md#edit-move-or-delete) and the
[runner test](../../mobile/test/sync_runner_test.dart) “a fixed catalog food
replaces the copy on the phone; entries keep the values they were logged with”.
