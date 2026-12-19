# ADR-0022 · Store the diary day separately from the time of logging

Accepted 2026-11-24 (#59). Extended 2026-11-28 (#64).

The phone chooses a calendar date and records the actual UTC logging time
separately. Deriving the day on the server would require knowing the phone's
time zone and still miss deliberate logging on past days.

Travel and later boundary changes must leave existing days intact. We
accept dependence on the phone's clock and an online lookup for older
installs missing account creation time. See [date selection](../design/diary.md)
and [diary tests](../../mobile/test/diary_test.dart).
