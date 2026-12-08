from collections.abc import Collection
from datetime import datetime
from decimal import Decimal
from uuid import UUID

from sqlalchemy import (
    Boolean,
    Numeric,
    Select,
    and_,
    cast,
    desc,
    func,
    literal,
    literal_column,
    or_,
    select,
    text,
    update,
)
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import InstrumentedAttribute
from sqlalchemy.sql.elements import ColumnElement

from ghbot.foods.models import Food


class FoodNotFound(Exception):
    """No food has the requested ID."""


class FoodOfAnotherUser(Exception):
    """The food ID belongs to a catalog row or another trainee."""


async def put_own_food(
    session: AsyncSession, user_id: UUID, food_id: UUID, values: dict[str, object]
) -> tuple[dict[str, object], bool]:
    """Create the caller's own food or replace it at a higher revision.

    The food is stored with `source` "trainee", and its `updated_at` is the
    time of the write, so a later pull picks it up. A deleted food stays
    unchanged at any revision (decision 31). A lower or equal revision leaves
    the food unchanged too. Return the stored food and whether this call created
    it. An ID that is a catalog food or another trainee's raises FoodOfAnotherUser.
    """
    statement = insert(Food).values(
        id=food_id,
        owner_id=user_id,
        source="trainee",
        updated_at=func.clock_timestamp(),
        **values,
    )
    changes = {name: getattr(statement.excluded, name) for name in values}
    changes["updated_at"] = func.clock_timestamp()
    written = (
        (
            await session.execute(
                statement.on_conflict_do_update(
                    index_elements=[Food.id],
                    set_=changes,
                    where=and_(
                        Food.owner_id == user_id,
                        Food.deleted.is_(False),
                        Food.revision < statement.excluded.revision,
                    ),
                ).returning(
                    *_SENT_COLUMNS,
                    literal_column("old.id IS NULL", Boolean).label("created"),
                )
            )
        )
        .mappings()
        .first()
    )
    if written is not None:
        await session.commit()
        answer = dict(written)
        return answer, bool(answer.pop("created"))
    stored = (
        (
            await session.execute(
                select(*_SENT_COLUMNS, Food.owner_id).where(Food.id == food_id)
            )
        )
        .mappings()
        .first()
    )
    if stored is None:
        raise RuntimeError("Food conflict row disappeared")
    answer = dict(stored)
    if answer.pop("owner_id") != user_id:
        raise FoodOfAnotherUser
    return answer, False


async def delete_own_food(session: AsyncSession, user_id: UUID, food_id: UUID) -> None:
    """Mark an owned food deleted and record its write time (decision 31).

    An already deleted food is unchanged. Raise FoodNotFound when the ID is
    missing, or FoodOfAnotherUser when it belongs to the catalog or another trainee.
    """
    statement = (
        update(Food)
        .where(Food.id == food_id, Food.owner_id == user_id, Food.deleted.is_(False))
        .values(deleted=True, updated_at=func.clock_timestamp())
        .returning(Food.id)
    )
    if await session.scalar(statement) is None:
        stored = (
            await session.execute(
                select(Food.owner_id, Food.deleted).where(Food.id == food_id)
            )
        ).one_or_none()
        if stored is None:
            raise FoodNotFound
        if stored.owner_id != user_id:
            raise FoodOfAnotherUser
        if stored.deleted:
            return
        await session.scalar(statement)
    await session.commit()


async def changed_foods(
    session: AsyncSession,
    user_id: UUID,
    since: datetime | None,
    used: Select[tuple[UUID | None]],
    pulled: Collection[UUID],
) -> list[dict[str, object]]:
    """Return distinct visible foods for a pull of this trainee's diary.

    These are its own foods and used foods changed since the marker, plus the
    foods in `pulled`, those of the entries returned, changed or not
    (decision 31).
    """
    statement = (
        _sent_foods(user_id)
        .where(or_(Food.id.in_(used), Food.owner_id == user_id))
        .order_by(Food.id)
    )
    if since is not None:
        statement = statement.where(or_(Food.updated_at >= since, Food.id.in_(pulled)))
    return [dict(row) for row in (await session.execute(statement)).mappings().all()]


def rounded(
    column: InstrumentedAttribute[float | None], digits: int = 1
) -> ColumnElement[Decimal]:
    """Round a stored double using PostgreSQL numeric half-up rules."""
    return func.round(cast(column, Numeric), digits)


def visible_foods(user_id: UUID) -> Select[tuple[Food]]:
    """Select catalog foods and foods owned by this trainee, deleted ones included.

    `put_entry` and pulls need deleted foods (decision 31).
    """
    return select(Food).where(or_(Food.owner_id.is_(None), Food.owner_id == user_id))


_SENT_COLUMNS = (
    Food.id,
    Food.name_ar,
    Food.name_en,
    rounded(Food.calories).label("calories"),
    rounded(Food.protein).label("protein"),
    rounded(Food.carbs).label("carbs"),
    rounded(Food.fat).label("fat"),
    Food.units,
    rounded(Food.density, 3).label("density"),
    Food.barcode,
    Food.owner_id.is_not(None).label("own"),
    Food.revision,
    Food.deleted,
)
"""A food's fields as the API sends them, with the rounding of decision 30."""


def _sent_foods(user_id: UUID) -> Select[tuple[object, ...]]:
    """Visible foods with the fields and rounding the API sends (decision 30)."""
    return visible_foods(user_id).with_only_columns(*_SENT_COLUMNS)


def _barcode_twins(code: str) -> list[str]:
    """Return the code and its UPC-A or EAN-13 equivalent, if any."""
    if len(code) == 12:
        return [code, "0" + code]
    if len(code) == 13 and code.startswith("0"):
        return [code, code[1:]]
    return [code]


async def find_by_barcode(
    session: AsyncSession, user_id: UUID, code: str
) -> dict[str, object] | None:
    """Match active visible foods by barcode, preferring own foods, then the largest ID."""
    statement = (
        _sent_foods(user_id)
        .where(Food.deleted.is_(False), Food.barcode.in_(_barcode_twins(code)))
        .order_by(desc(Food.owner_id.is_not(None)), desc(Food.id))
        .limit(1)
    )
    row = (await session.execute(statement)).mappings().first()
    return dict(row) if row is not None else None


async def search_foods(
    session: AsyncSession, user_id: UUID, query: str
) -> list[dict[str, object]]:
    """Search active visible foods using the same SQL cleaning as stored names.

    Return at most 20 foods whose names contain the cleaned query or are
    similar enough to it: the trainee's own foods first, then names that start
    with the query, then the most similar. An empty cleaned query returns none.
    """
    cleaned = await session.scalar(select(func.food_search_clean(query)))
    if not cleaned:
        return []

    await session.execute(text("SET LOCAL pg_trgm.word_similarity_threshold = 0.5"))
    escaped = cleaned.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    contains = Food.search.ilike(f"%{escaped}%", escape="\\")
    starts = or_(
        Food.search.ilike(f"{escaped}%", escape="\\"),
        Food.search.ilike(f"% | {escaped}%", escape="\\"),
    )
    score = func.word_similarity(cleaned, Food.search)
    statement = (
        _sent_foods(user_id)
        .where(
            Food.deleted.is_(False),
            or_(contains, literal(cleaned).op("<%")(Food.search)),
        )
        .order_by(desc(Food.owner_id.is_not(None)), desc(starts), desc(score), Food.id)
        .limit(20)
    )
    rows = (await session.execute(statement)).mappings().all()
    return [dict(row) for row in rows]
