"""Diary entries stored for a trainee.

For other modules:
    FoodLogEntry: the persisted diary row.

For wiring the app (main.py):
    router:
        GET /me/food-log/changes: return the caller's changed entries, and
            their changed own and used foods, since an optional marker, plus
            the next overlapping marker.
            The foods of the returned entries come too, changed or not. The
            marker, `since`, is a time-zone-aware timestamp, such as ISO 8601.
        PUT /me/food-log/entries/{id}: save the entry if its revision is newer,
            else return the stored one; 409 if another trainee owns the id.
            `unit` (a code from `UNIT_CODES` or `ml`), `unit_count` and
            `unit_grams` are all set or all null. When set, `grams` must equal
            `unit_count × unit_grams` rounded half up to 0.1. A newer revision
            without the unit fields clears them.
        DELETE /me/food-log/entries/{id}: mark the entry deleted for good, even
            before it is saved; 409 if another trainee owns the id.
"""

from ghbot.food_log.models import FoodLogEntry
from ghbot.food_log.router import router

__all__ = ["FoodLogEntry", "router"]
