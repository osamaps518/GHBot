# How GHBot works

```
Flutter screens <-> one Drift / SQLite file per user
   |                        |
   | direct requests        | SyncRunner
   +------ AuthSession -----+
               | bearer token
          FastAPI modules
               | SQLAlchemy
           PostgreSQL
```

| Area | Authority and calls | Offline |
|---|---|---|
| [Session](mobile-session.md) | Development token and /me establish identity | Restore a known identity on this device |
| [Profiles and targets](profiles-and-targets.md) | Direct reads and saves. Server validates and calculates | Read last successful pair |
| [Foods](foods.md) | Direct catalog search and barcode lookup. Reviewed seeds supply server data | Look up stored foods and manage own foods |
| [Diary](diary.md) | Phone chooses day and totals. Server checks the snapshot | Log, edit, move and delete locally |
| [Sync](sync.md) | Server settles revisions for entries and own foods. The phone reads its local copy | Changes wait for a successful run |

## Module boundaries

[FastAPI](../adr/ADR-0001-fastapi.md) runs a
[modular monolith](../adr/ADR-0002-modular-monolith.md) over
[PostgreSQL](../adr/ADR-0004-postgresql.md). The public interfaces are
[auth](../../backend/src/ghbot/auth/__init__.py) for identities,
[profiles](../../backend/src/ghbot/profiles/__init__.py) for onboarding,
[targets](../../backend/src/ghbot/targets/__init__.py) for recommendations
and overrides, [foods](../../backend/src/ghbot/foods/__init__.py) for
visible foods and [food_log](../../backend/src/ghbot/food_log/__init__.py)
for entries and pulls. The [Flutter app](../adr/ADR-0003-flutter.md)
mirrors these areas and shares transport, failures, theme and
[storage](../adr/ADR-0012-drift.md) in `core/`.

In a backend package, `router.py` maps HTTP to calls. `schemas.py` checks
the body alone, including relationships between fields. `application.py`
owns queries and rules that need state or today's date. `models.py` maps
storage and `exceptions.py` names domain failures. Use only the files needed.

Routes and `dependencies.py` translate module errors. Consumers of
`CurrentUser` and `SavedProfile` inherit their errors. A direct caller
decides what another module's exception means for its own route. Keep
FastAPI out of application logic. The [app factory](../../backend/src/ghbot/main.py)
handles malformed validation responses centrally. On mobile, feature APIs
translate transport failures for screens or the sync runner.

## Ownership and transport

Protected routes derive the user from the verified token. Follow
[credentials and Android backup](mobile-session.md),
[private profiles, history and calorie limits](profiles-and-targets.md),
[food visibility](foods.md) and [write conflicts and pull isolation](sync.md#conflicts).
The API does not enable cross-origin response access
([test_api_does_not_enable_cors](../../backend/tests/test_auth.py)).
CORS cannot authenticate a caller. Hosting, certificates, production
logging and server access controls await deployment planning.

## Sensitive data

The [session configuration](../adr/ADR-0006-async-sqlalchemy.md) hides bound
parameters in SQL errors and logs. PostgreSQL can still include a rejected
row in its own message. Before adding health-data CHECK or NOT NULL
constraints, handle DBAPIError and log only type and SQL. The diary writer
already does this. See [test_failed_write_keeps_entry_values_out_of_logs](../../backend/tests/test_food_log.py)
and [test_failed_profile_insert_does_not_log_health_values](../../backend/tests/test_profiles.py).

Invalid ranges and ages fail before persistence. Validation errors serialize
NaN, infinities and lone surrogates safely as text in a 422 response.
See [test_non_finite_number_gives_422](../../backend/tests/test_profiles.py)
and [test_lone_surrogate_in_token_subject_returns_422](../../backend/tests/test_auth.py).
