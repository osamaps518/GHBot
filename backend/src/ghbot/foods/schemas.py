from decimal import ROUND_HALF_UP, Decimal
from typing import Annotated, Self
from uuid import UUID

from pydantic import (
    BaseModel,
    Field,
    PlainSerializer,
    StringConstraints,
    field_validator,
    model_validator,
)

UNIT_CODES = (
    "piece",
    "piece_small",
    "piece_medium",
    "piece_large",
    "slice",
    "cup",
    "glass",
    "small_cup",
    "tablespoon",
    "teaspoon",
    "serving",
    "plate",
    "bowl",
    "ladle",
    "loaf",
    "sandwich",
    "skewer",
    "handful",
    "scoop",
    "bar",
    "packet",
    "can",
    "bottle",
    "clove",
    "bunch",
)
FoodName = Annotated[
    str, StringConstraints(min_length=1, max_length=80, pattern=r"^[^\x00]*$")
]
Calories = Annotated[
    Decimal,
    Field(ge=0, le=900, decimal_places=1),
    PlainSerializer(float, when_used="json"),
]
Macro = Annotated[
    Decimal,
    Field(ge=0, le=100, decimal_places=1),
    PlainSerializer(float, when_used="json"),
]


class OwnFoodBody(BaseModel):
    revision: int = Field(ge=1, le=2_147_483_647)
    name_ar: FoodName | None = None
    name_en: FoodName | None = None
    calories: Calories
    protein: Macro
    carbs: Macro
    fat: Macro
    barcode: Annotated[str, StringConstraints(pattern=r"^[0-9]{8,14}$")] | None = None

    @model_validator(mode="after")
    def check_food(self) -> Self:
        """Require a name, no blank names and at most 100 g of macros in all (decision 38)."""
        names = [name for name in (self.name_ar, self.name_en) if name is not None]
        if not names:
            raise ValueError("At least one name is required")
        if any(not name.strip() for name in names):
            raise ValueError("Given names cannot contain only spaces")
        if self.protein + self.carbs + self.fat > 100:
            raise ValueError("Combined macros cannot exceed 100 g")
        return self


class FoodResponse(BaseModel):
    """A food as the API sends it, with the rounding of decision 30."""

    id: UUID
    name_ar: str | None
    name_en: str | None
    calories: float
    protein: float
    carbs: float
    fat: float
    units: dict[str, float]
    density: float | None
    barcode: str | None
    own: bool
    revision: int
    deleted: bool

    @field_validator("units")
    @classmethod
    def round_units(cls, units: dict[str, float]) -> dict[str, float]:
        """Round each unit's weight to tenths of a gram, half up (decision 30)."""
        return {
            code: float(Decimal(str(value)).quantize(Decimal("0.1"), ROUND_HALF_UP))
            for code, value in units.items()
        }
