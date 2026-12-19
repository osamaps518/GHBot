# ADR-0007 · Store onboarding profiles separately from user identities

Storage accepted. [Age eligibility](../design/profiles-and-targets.md#profiles) changed 2026-10-26 (#32).

A missing profile row means onboarding is incomplete. Keeping health fields
off the auth table separates their lifecycle. We collect birth month and
year only. An invented day would look real, and the conservative age check
can keep an adult waiting until the end of their birth month.

English text codes for sex, activity and goal avoid a custom PostgreSQL enum
migration on every addition. Renaming or removing a code still requires
mapping old rows so clients can parse them. Metric doubles avoid imposing
fixed decimal rounding. Read models omit save ranges so tightening a limit
doesn't strand an existing profile.

Check [profile tests](../../backend/tests/test_profiles.py) before changing
stored codes or validation.
