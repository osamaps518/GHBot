# Profiles and targets

## Profiles

[Current requirements](../product.md#where-the-requirements-came-from)
link the agreed inputs and examples. The development account can exist
before eligibility is checked. A missing row yields 404 for profile and
targets. A refresh with no profile clears the cached pair and opens
onboarding. Targets missing despite a profile is an error.

[save_profile](../../backend/src/ghbot/profiles/application.py) checks ages
18–100 at the server's UTC date using the last day of the birth month.
The upper bound catches typos. Ahmad's 13–100 range was narrowed for
adult onboarding (#32), with teen mode separate (#22). Out-of-range
saves return 422. [Phone validation](../../mobile/lib/profiles/profile.dart)
checks the same ranges before sending. Reads calculate age but omit save limits so older data
remains readable and can be corrected on edit ([ADR-0007](../adr/ADR-0007-profile-storage.md)).

The token determines whose profile supplies targets. Body IDs cannot
redirect a write. See [profile tests](../../backend/tests/test_profiles.py)
`test_profiles_are_private_to_each_user` and
`test_profile_owner_cannot_be_changed_by_body_ids`.

## Effective targets

[response_for](../../backend/src/ghbot/targets/schemas.py) returns current
recommendations alongside the effective values. Without a custom row
these coincide. Maintenance, goal adjustment and the age flag always
come from [recalculation](../adr/ADR-0008-on-demand-targets.md).
See [agreed examples](https://github.com/osamaps518/GHBot/issues/8)
and [target tests](../../backend/tests/test_targets.py).

[Manual targets](https://github.com/osamaps518/GHBot/issues/48#issuecomment-7064103446)
survive profile edits. [PR #97](https://github.com/osamaps518/GHBot/pull/97)
implements issue #21 as of Nov 28. The
[later requirements](https://github.com/osamaps518/GHBot/issues/21#issuecomment-7253339439)
are separate from this behavior.

- PUT to `/me/targets/custom` accepts whole numbers up to 6000 kcal and
  nonnegative protein, fat and carbs up to 500, 300 and 1000 g respectively.
  Macro energy (4 kcal/g protein and carbs, 9 for fat) must differ by less
  than 100 kcal. The form checks ranges and energy before sending.
- [calorie_minimum](../../backend/src/ghbot/targets/application.py) enforces
  1500 kcal for male profiles and 1200 for female profiles. The server
  returns the floor with a below-minimum 422. The phone has no separate floor.
- If an older custom row falls below the current floor, the read raises
  effective calories without rewriting the row. Protein and fat have floors
  of 1.6 g/kg and 20% of calories. Carbs can fall to fit remaining energy,
  even when only the allowed energy gap caused the excess. Fill available
  calories with carbs up to 65%, then protein up to 2.2 g/kg, then fat up to
  35%. These caps limit additions. At BMI ≥ 30 protein calculations use
  weight at BMI 25. The response flags raised calories and changed macros
  separately.
- A save records the custom values and that day's recommendation. DELETE
  records the former values and recommendation only when removing a row.
  Repeating reset does nothing. There is no history screen or history of
  automatic recalculations yet.

[Backend tests](../../backend/tests/test_custom_targets.py) check
`test_custom_targets_are_private_and_survive_profile_changes`,
`test_each_profile_sex_enforces_its_minimum_on_save` and
`test_read_raises_older_custom_targets_to_minimum`.

## Cache and failures

[AppFlow](../../mobile/lib/app_flow.dart) fetches both resources together
on refresh. A profile PUT is followed by a targets GET. If that GET fails
the profile may already be committed while the phone retains the previous
pair. A custom save or reset returns targets directly. The cache keeps
effective and recommended values for offline display. Offline writes
show a connection error and leave the cache unchanged
([ADR-0013](../adr/ADR-0013-online-profile-writes.md)).
See [mobile tests](../../mobile/test/custom_targets_test.dart) and
[stale result handling](mobile-session.md#cold-start).
