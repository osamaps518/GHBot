# Mobile session

## Cold start

```
AppFlow.start -> restore name, ID and creation time
  no name     -> sign in online
  legacy name -> fetch missing identity fields online
  known user  -> open user database and start sync
                    |-- cached pair -> show immediately, refresh silently
                    +-- no pair     -> wait for profile and targets
                                         |-- missing profile -> onboarding
                                         +-- failure -> error and Retry
profile and targets -> age warning if needed -> diary
```

[AppFlow](../../mobile/lib/app_flow.dart) reads the warning mark per user.
Above 78, the server flags reduced confidence in the estimate. Acknowledging
once on this device leaves the warning icon beside calories. A fresh install
without the mark shows the warning again. Targets opens over today's diary
and Edit my info opens from Targets. Screens manage local forms and diary
navigation ([ADR-0009](../adr/ADR-0009-app-flow.md)).

A failed background refresh keeps the cached pair. Requests carry a start
sequence number. Profile and target results advance separately so a late
profile save can still supply a profile after a newer custom save supplied
targets. Disposed flows drop pending results and stop [sync](sync.md)
before closing storage. See [offline tests](../../mobile/test/offline_test.dart)
and [custom target tests](../../mobile/test/custom_targets_test.dart).

## Development identity

Development sign-in (#6, 2026-10-20) lets anyone who knows a name
impersonate its user. The backend requires
explicit `ENVIRONMENT=development` and a secret of at least 32 characters.
`POST /dev/token` uses PyJWT to issue a 15-minute HS256 token.
`CurrentUser` verifies it before the first protected request creates
an internal UUIDv7 identity ([ADR-0005](../adr/ADR-0005-identity.md)).
Missing, malformed, expired or wrongly signed credentials, unsigned tokens,
HS512 and missing sub, iat or exp get the same 401 without creating a user.

[Auth tests](../../backend/tests/test_auth.py) cover
`test_dev_auth_refuses_other_environments`,
`test_dev_auth_requires_an_explicit_environment`,
`test_dev_auth_rejects_a_31_character_secret`,
`test_dev_token_is_signed_and_short_lived` and
`test_invalid_credentials_get_the_same_401`.

[AuthSession](../../mobile/lib/auth/auth_session.dart) completes token and
`GET /me` calls before replacing the active identity. Preferences store the
name, internal ID and UTC creation time. The token stays in memory and goes
only to the configured backend in the Authorization header, never in the
URL or request body. Restored sessions obtain it on demand and retry once
with a fresh token after 401. Concurrent requests share the token request.
A 401 after a subject change ends the old request without retrying it
under the new account. See [session tests](../../mobile/test/auth_session_test.dart).

There is no sign-out screen. A new session for another user opens a different
private `user_data/<userId>.sqlite` file. An old runner stops making calls
on identity change. Signing in with the same name after reinstall recovers
server data. [Onboarding tests](../../mobile/test/onboarding_test.dart)
check stored fields and headers, two users on one phone, a 79-year-old
entering the diary and per-user warning acknowledgement.

## Backup and transport

[Android 12 and later](../../mobile/android/app/src/main/res/xml/data_extraction_rules.xml)
exclude user files from cloud backup and device transfer.
[Older Android](../../mobile/android/app/src/main/res/xml/full_backup_content.xml)
excludes them from backup. Preferences including name and ID remain eligible.
The unlocked device can expose cached data ([ADR-0014](../adr/ADR-0014-user-files.md)).
Review backup, credentials, session storage and recovery before production.

[validateApiBaseUrl](../../mobile/lib/main.dart) requires HTTPS and a host
in release builds. The Dart client needs its own check beyond the Android
manifest. Debug and profile builds allow HTTP for local development.
See “release builds require an HTTPS backend address” in
[app tests](../../mobile/test/app_test.dart).
