# ADR-0009 · AppFlow coordinates session and onboarding while screens own feature state

Accepted. [Cached startup](ADR-0014-user-files.md) replaced the original load on 2026-11-18 (#52). Diary navigation replaced the original screen choice on 2026-11-24 (#59).

One notifier coordinates identity, onboarding, age warning and profile
and target results shared across screens. Screens own their forms and
listen directly to Drift for diary changes. A second diary notifier would
only relay live query results.

We considered [Flutter’s case study](https://docs.flutter.dev/app-architecture/case-study)
with view models, repositories and data grouped by type. Mirroring backend
modules avoids those layers and an extra state package. The cost is that
[AppFlow](../../mobile/lib/app_flow.dart) must handle stale answers across
screens. See [startup and navigation](../design/mobile-session.md).
