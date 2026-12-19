# ADR-0014 · Isolate each user's offline data in a separate database

Accepted 2026-11-18 (#52). Backup rationale extended 2026-11-28 (#62).

Open one private file per internal user ID. Wiping on account change would
destroy unsent entries. Filtering a shared file would expose another user's
data with one missed predicate. Separate files leave cached data accessible
on an unlocked phone, even before the server can reject a blocked account.

Exclude those files from backup and device transfer. A restored unsent edit
could carry a higher revision than a newer edit from another phone and
overwrite it. A fresh pull restores only what reached the server.

This replaced mandatory token acquisition at startup and waiting for remote
data on every launch. First sign-in and onboarding still require a connection.
Check [session and backup](../design/mobile-session.md) and
[user database tests](../../mobile/test/user_database_test.dart) when
replacing development sign-in.
