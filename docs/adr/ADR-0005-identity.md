# ADR-0005 · Keep user identities independent of the authentication provider

Approach accepted 2026-10-07. Production provider deferred.

Domain tables reference our user ID. A provider subject lives only on the
user row. Mapping that subject adds a lookup but avoids changing every
foreign key when providers change.

[CurrentUser](../../backend/src/ghbot/auth/dependencies.py) goes through
[AuthProvider](../../backend/src/ghbot/auth/provider.py) so routes need no
provider-specific checks. The production intent is delegated password and
session management. Review the mapping, recovery and storage when replacing
[development sign-in](../design/mobile-session.md).
