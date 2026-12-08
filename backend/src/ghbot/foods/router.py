from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, HTTPException, Path, Query, Response

from ghbot.auth import CurrentUser
from ghbot.database import SessionDependency
from ghbot.foods.application import (
    FoodNotFound,
    FoodOfAnotherUser,
    delete_own_food,
    find_by_barcode,
    put_own_food,
    search_foods,
)
from ghbot.foods.schemas import FoodResponse, OwnFoodBody

router = APIRouter()


@router.get("/foods", response_model=list[FoodResponse])
async def get_foods(
    q: Annotated[str, Query(min_length=1, max_length=100, pattern=r"^[^\x00]*$")],
    user: CurrentUser,
    session: SessionDependency,
) -> list[dict[str, object]]:
    return await search_foods(session, user.id, q)


@router.get("/foods/barcode/{code}", response_model=FoodResponse)
async def get_food_by_barcode(
    code: Annotated[str, Path(pattern=r"^[0-9]{8,14}$")],
    user: CurrentUser,
    session: SessionDependency,
) -> dict[str, object]:
    """Return the newest matching own food before a catalog match (decision 40).

    Raise 404 when no visible food matches.
    """
    food = await find_by_barcode(session, user.id, code)
    if food is None:
        raise HTTPException(status_code=404, detail="Food not found")
    return food


@router.put("/me/foods/{id}", response_model=FoodResponse)
async def put_food(
    id: UUID,
    body: OwnFoodBody,
    user: CurrentUser,
    session: SessionDependency,
    response: Response,
) -> dict[str, object]:
    try:
        stored, created = await put_own_food(session, user.id, id, body.model_dump())
    except FoodOfAnotherUser:
        raise HTTPException(status_code=409, detail="Food ID is not owned") from None
    if created:
        response.status_code = 201
    return stored


@router.delete("/me/foods/{id}", status_code=204)
async def delete_food(
    id: UUID, user: CurrentUser, session: SessionDependency
) -> Response:
    try:
        await delete_own_food(session, user.id, id)
    except FoodNotFound:
        raise HTTPException(status_code=404, detail="Food not found") from None
    except FoodOfAnotherUser:
        raise HTTPException(status_code=409, detail="Food ID is not owned") from None
    return Response(status_code=204)
