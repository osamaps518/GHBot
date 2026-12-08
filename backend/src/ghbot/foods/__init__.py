"""Catalog and owned foods stored in one table.

For other modules:
    Calories, Macro: the per-100 g value types, 0–900 and 0–100 with one
        decimal (decision 38); a diary entry uses the same ones, so every
        own food can be logged.
    Food: the persisted food row.
    FoodResponse: a food as the API sends it.
    UNIT_CODES: the unit codes a food's `units` may use, in the order the app
        lists them.
    changed_foods: visible foods for a pull, rounded like search: the
        trainee's own foods and used foods that changed since a marker, and
        those of the pulled entries, changed or not. Includes deleted own foods.
    visible_foods: select the catalog and a trainee's own foods.

For wiring the app (main.py):
    router:
        GET /foods?q=: up to 20 active catalog and own foods whose Arabic or
            English name matches q, own foods first.
        GET /foods/barcode/{code}: one active catalog or own food matching the
            code or its 12/13-digit twin, newest own food first, or 404 if none matches.
        PUT /me/foods/{id}: save the caller's own food if its revision is newer
            and it is active, else return the stored one; 409 if the id is a
            catalog food or another trainee's.
        DELETE /me/foods/{id}: mark an own food deleted; 204 for repeat deletes,
            404 for an unknown id, 409 for a catalog or another trainee's id.
"""

from ghbot.foods.application import changed_foods, visible_foods
from ghbot.foods.models import Food
from ghbot.foods.router import router
from ghbot.foods.schemas import UNIT_CODES, Calories, FoodResponse, Macro

__all__ = [
    "UNIT_CODES",
    "Calories",
    "Food",
    "FoodResponse",
    "Macro",
    "changed_foods",
    "router",
    "visible_foods",
]
