# Diary and own-food sync

[`mobile/lib/app_flow.dart::AppFlow`](../../mobile/lib/app_flow.dart) starts one
[`mobile/lib/core/sync_runner.dart::SyncRunner`](../../mobile/lib/core/sync_runner.dart) when it opens a user's
database. It runs immediately, on resume and two seconds after the last
diary write or local own-food save. Requests during a pass coalesce into
another pass. There is no Android background job or connectivity watcher.

## Create, log and delete offline

Make maamoul, log it and delete the food before reconnecting. Its row now
has revision 2, sent revision 0 and a deletion flag. The entry still needs
the food. [PR #114](https://github.com/osamaps518/GHBot/pull/114) added
the final send phase.

```
Phone                                      Server
PUT /me/foods/{id} at revision 1       ->  create or return stored food
PUT /me/food-log/entries/{entryId}     ->  verify snapshot and keep entry
DELETE /me/foods/{id}                  ->  keep food marked deleted
GET /me/food-log/changes               <-  entries, foods and next marker
```

1. [AppDatabase](../../mobile/lib/core/database.dart) lists unsent foods
   and the runner rereads each before sending. A deleted food with no
   confirmed write goes at its pre-delete revision unless refused. For a
   previously confirmed food the delete supersedes any unsent edit.
   Catalog rows stay at revision 0.
2. Send eligible entries. An unconfirmed food creation or active edit,
   even refused, blocks its entries. A known food awaiting deletion is
   usable. Entry deletes never wait for a food. Send them even for unseen
   entries because a previous PUT may have arrived.
3. Send food deletes after entries. A new food missed by the first phase
   waits until created or refused. The server accepts entries referencing
   the caller's deleted foods, so older entries remain editable.
4. Pull. If deletion or pull released a waiting entry, run again immediately.

A refused creation has a different outcome. Delete skips the refused PUT.
If the food never existed on the server, DELETE returns 404. The phone
confirms the deletion and the waiting entry becomes eligible. Its next
PUT can still get [422 food_not_visible](../../backend/src/ghbot/food_log/router.py).
That entry stays local and refused. The runner tests cover the 404,
without a dependent entry in that example.

A retryable API failure stops the pass, including any remaining pull.
Retry after 30 seconds, doubling up to five minutes and resetting on success.
Diary writes by sync itself can bring a retry forward or cause an extra pull.
Server food writes on the phone do not trigger a run. Lose the reply to
the entry PUT above and the next pass repeats that PUT, then deletes and
pulls. Lose only the DELETE reply and just the delete needs resending.

## Conflicts

[ADR-0020](../adr/ADR-0020-row-revisions.md) explains revision ordering.
Compare [FoodsApi](../../mobile/lib/foods/foods_api.dart) with
[FoodLogApi](../../mobile/lib/food_log/food_log_api.dart).

| Event | Result |
|---|---|
| PUT at equal or lower revision | Server returns its stored row. The unchanged sender adopts it, even on a tie. |
| Edit during PUT | Keep the newer local revision pending. A food acknowledgement can advance its sent revision without replacing the edit. A deleted food reply always wins. |
| PUT returns 409 or 422 | Mark the unchanged revision refused. Edits clear refusal. Deletes can proceed even for refused rows. Other eligible rows continue. |
| Entry DELETE | Server keeps a tombstone even for an unknown ID. Remove the unchanged local row on success, 409 or 422. The latter two indicate an ownership or input problem retry cannot fix. |
| Food DELETE | Keep the hidden local row for diary joins. Confirm the matching revision on success, 404 (possibly never created) or 409. |
| Live row pulled | Protect pending or refused changes and local deletions. Replace confirmed entries only at a different revision. Catalog corrections replace foods without changing [entry snapshots](diary.md). |
| Server deletion pulled | Remove the entry or retain a hidden food even over a newer or refused edit. A stale active food cannot restore it. |

## Pull and recovery

[`food_log/application.py::pull_changes`](../../backend/src/ghbot/food_log/application.py) takes database
time minus 30 seconds before querying. It selects the caller's entries
including tombstones with `updated_at >= since`, and
[changed_foods](../../backend/src/ghbot/foods/application.py) returns changed
used or owned foods plus every food needed by returned entries. Writes use
the database clock at write time. With no marker, reinstall recovers the
whole server copy, including unused own foods. Unsent changes cannot return.

The phone stores foods, entries and the opaque next marker in one transaction.
Interruption leaves the old marker. Skipping repeated confirmed entry revisions
prevents an endless cycle of writes and pulls inside the
[overlap](../adr/ADR-0023-pull-windows.md). Catalog corrections can keep
revision 0, so the same shortcut would miss them.

The runner checks identity before each send and pull. Pull checks again
after reading the marker and after the response. Closing stops new calls
and waits for the active pass before closing the [user file](mobile-session.md).
The server derives ownership from the token and checks it in the write.
See [entry tests](../../backend/tests/test_food_log.py) for
`test_only_the_owner_can_sync_entries_for_a_deleted_food`,
`test_other_trainee_cannot_replace_or_delete_entry`,
`test_pull_never_returns_other_trainees_own_foods` and
`test_pull_returns_deleted_entry_and_excludes_other_trainee`.
[Own-food tests](../../backend/tests/test_own_foods.py) cover
`test_entry_cannot_use_another_trainees_new_food` and
`test_own_food_is_pulled_without_an_entry_only_when_changed`.

## Cost and limits

Entries have an index on `(user_id, updated_at)`. Including unused own
foods made the incremental food query scan the table. On 2026-11-28 with
20,000 catalog rows, 40,000 own rows (2,000 trainees × 20) and 3,000 entries
for one trainee, local time rose from 1.4 ms to 8.1 ms after #65. A partial
owner index with UNION still read catalog rows and took 3–5.6 ms. The
then-current 240-row catalog took under 1 ms with few trainees. Recheck
around 100,000 food rows or above about 20 ms per pull.

The [loader](../../backend/src/ghbot/foods/seed.py) validates first and
commits per source group. A local 239-row Open Food Facts load measured
with `time.perf_counter()` inside the loader took 0.140 s on 2026-11-24.
That single run cannot guarantee every write commits inside the overlap.

[Runner tests](../../mobile/test/sync_runner_test.dart) use real in-memory
Drift queries and a stand-in server for delayed, failed and lost replies.
This covers sends (#61, 2026-11-25) and pulls (#62, 2026-11-28).
[App tests](../../mobile/test/app_sync_test.dart) cover startup, resume and
reinstall. The stand-in can drift from the separately tested backend.
No automated emulator test connects the two.
