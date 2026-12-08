import asyncio
from datetime import UTC, datetime, timedelta
from uuid import UUID, uuid7

import pytest
from sqlalchemy import create_engine, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from ghbot.config import Settings
from ghbot.foods.application import delete_own_food

CATALOG_BARCODE = "2999000000668"


@pytest.fixture
def engine():
    engine = create_engine(Settings().database_url.get_secret_value())
    yield engine
    engine.dispose()


@pytest.fixture
def catalog_food(engine):
    food_id = uuid7()
    with engine.begin() as connection:
        connection.execute(
            text("""INSERT INTO foods (id, name_ar, source, source_id, barcode, calories,
                 protein, carbs, fat) VALUES (:id, 'طعام عام', 'regional', :source_id,
                 :barcode, 100, 1, 2, 3)"""),
            {"id": food_id, "source_id": str(food_id), "barcode": CATALOG_BARCODE},
        )
    yield str(food_id)
    with engine.begin() as connection:
        connection.execute(text("DELETE FROM foods WHERE id = :id"), {"id": food_id})


def own_food(**changes):
    return {
        "revision": 1,
        "name_ar": "حمص بيتي",
        "name_en": "Home hummus",
        "calories": 170.0,
        "protein": 8.0,
        "carbs": 15.0,
        "fat": 9.0,
        "barcode": "12345678",
        **changes,
    }


def test_create_replace_and_stale_revision_return_stored_food(client, auth_headers):
    headers = auth_headers()
    food_id = str(uuid7())
    url = f"/me/foods/{food_id}"
    first = client.put(url, headers=headers, json=own_food())
    assert first.status_code == 201
    assert first.json() == {
        "id": food_id,
        "name_ar": "حمص بيتي",
        "name_en": "Home hummus",
        "calories": 170.0,
        "protein": 8.0,
        "carbs": 15.0,
        "fat": 9.0,
        "units": {},
        "density": None,
        "barcode": "12345678",
        "own": True,
        "revision": 1,
        "deleted": False,
    }
    newer = client.put(
        url, headers=headers, json=own_food(revision=2, name_en="Hummus")
    )
    stale = client.put(url, headers=headers, json=own_food())
    equal = client.put(
        url, headers=headers, json=own_food(revision=2, name_en="Ignored")
    )
    assert newer.status_code == 200
    assert newer.json()["name_en"] == "Hummus"
    assert stale.status_code == 200
    assert stale.json() == newer.json()
    assert equal.status_code == 200
    assert equal.json() == newer.json()


def test_own_food_is_private_in_search_and_pull(client, auth_headers):
    owner, other = auth_headers(), auth_headers()
    food_id = str(uuid7())
    assert (
        client.put(
            f"/me/foods/{food_id}",
            headers=owner,
            json=own_food(
                owner_id=client.get("/me", headers=other).json()["id"],
                source="regional",
            ),
        ).status_code
        == 201
    )

    owner_search = client.get("/foods", headers=owner, params={"q": "حمص بيتي"})
    other_search = client.get("/foods", headers=other, params={"q": "حمص بيتي"})
    owner_pull = client.get("/me/food-log/changes", headers=owner)
    other_pull = client.get("/me/food-log/changes", headers=other)

    assert [row["id"] for row in owner_search.json()] == [food_id]
    assert other_search.json() == []
    assert [row["id"] for row in owner_pull.json()["foods"]] == [food_id]
    assert other_pull.json()["foods"] == []


def test_catalog_and_other_trainees_ids_cannot_be_replaced(
    client, auth_headers, catalog_food
):
    owner, other = auth_headers(), auth_headers()
    own_id = str(uuid7())
    original = client.put(f"/me/foods/{own_id}", headers=owner, json=own_food()).json()

    def catalog_row():
        found = client.get("/foods", headers=owner, params={"q": "طعام عام"}).json()
        return next(row for row in found if row["id"] == catalog_food)

    catalog_before = catalog_row()

    for food_id in (own_id, catalog_food):
        refused = client.put(
            f"/me/foods/{food_id}", headers=other, json=own_food(revision=2)
        )
        assert refused.status_code == 409

    assert (
        client.put(f"/me/foods/{own_id}", headers=owner, json=own_food()).json()
        == original
    )
    assert catalog_row() == catalog_before
    assert catalog_before["revision"] == 0


def test_delete_keeps_an_own_food_and_can_be_repeated(client, auth_headers):
    headers = auth_headers()
    url = f"/me/foods/{uuid7()}"
    created = client.put(url, headers=headers, json=own_food())
    assert created.status_code == 201

    for _ in range(2):
        deleted = client.delete(url, headers=headers)
        assert deleted.status_code == 204
        assert deleted.content == b""

    stored = client.put(url, headers=headers, json=own_food())
    assert stored.status_code == 200
    assert stored.json() == {**created.json(), "deleted": True}


def test_delete_still_deletes_a_food_created_while_it_runs(
    client, auth_headers, engine, monkeypatch
):
    user_id = UUID(client.get("/me", headers=auth_headers()).json()["id"])
    food_id = uuid7()

    async def delete():
        async_engine = create_async_engine(Settings().database_url.get_secret_value())
        sessions = async_sessionmaker(async_engine, expire_on_commit=False)
        try:
            async with sessions() as session:
                scalar = session.scalar
                first_call = True

                async def scalar_with_concurrent_create(statement):
                    nonlocal first_call
                    result = await scalar(statement)
                    if first_call:
                        first_call = False
                        assert result is None
                        with engine.begin() as connection:
                            connection.execute(
                                text("""
                                    INSERT INTO foods
                                        (id, name_en, source, owner_id, calories,
                                         protein, carbs, fat, revision)
                                    VALUES (:id, 'x', 'trainee', :owner, 1, 1, 1, 1, 1)
                                """),
                                {"id": food_id, "owner": user_id},
                            )
                    return result

                monkeypatch.setattr(session, "scalar", scalar_with_concurrent_create)
                await delete_own_food(session, user_id, food_id)
        finally:
            await async_engine.dispose()

    try:
        asyncio.run(delete())
        with engine.connect() as connection:
            deleted = connection.execute(
                text("SELECT deleted FROM foods WHERE id = :id"), {"id": food_id}
            ).scalar_one()
        assert deleted is True
    finally:
        with engine.begin() as connection:
            connection.execute(
                text("DELETE FROM foods WHERE id = :id"), {"id": food_id}
            )


def test_delete_unknown_food_returns_404(client, auth_headers):
    response = client.delete(f"/me/foods/{uuid7()}", headers=auth_headers())

    assert response.status_code == 404
    assert response.json() == {"detail": "Food not found"}


def test_cannot_delete_catalog_or_another_trainees_food(
    client, auth_headers, catalog_food
):
    owner, other = auth_headers(), auth_headers()
    own_id = str(uuid7())
    url = f"/me/foods/{own_id}"
    assert client.put(url, headers=owner, json=own_food()).status_code == 201

    for food_id in (catalog_food, own_id):
        response = client.delete(f"/me/foods/{food_id}", headers=other)
        assert response.status_code == 409
        assert response.json() == {"detail": "Food ID is not owned"}

    assert client.put(url, headers=owner, json=own_food()).json()["deleted"] is False


def test_database_rejects_a_deleted_catalog_food(engine, catalog_food):
    with (
        pytest.raises(IntegrityError, match="foods_deleted_own"),
        engine.begin() as connection,
    ):
        connection.execute(
            text("UPDATE foods SET deleted = true WHERE id = :id"),
            {"id": catalog_food},
        )


def test_delete_is_final_against_a_higher_revision(client, auth_headers):
    headers = auth_headers()
    url = f"/me/foods/{uuid7()}"
    created = client.put(url, headers=headers, json=own_food())
    assert created.status_code == 201
    assert client.delete(url, headers=headers).status_code == 204

    late = client.put(
        url,
        headers=headers,
        json=own_food(revision=2, name_en="Renamed", calories=200),
    )

    assert late.status_code == 200
    assert late.json() == {**created.json(), "deleted": True}


def test_delete_hides_an_own_food_from_search_and_barcode(client, auth_headers):
    headers = auth_headers()
    food_id = str(uuid7())
    url = f"/me/foods/{food_id}"
    code = "2999000000669"
    assert (
        client.put(url, headers=headers, json=own_food(barcode=code)).status_code == 201
    )

    def search():
        return client.get("/foods", headers=headers, params={"q": "Home hummus"})

    assert food_id in {food["id"] for food in search().json()}
    barcode_url = f"/foods/barcode/{code}"
    assert client.get(barcode_url, headers=headers).json()["id"] == food_id
    assert client.delete(url, headers=headers).status_code == 204

    assert food_id not in {food["id"] for food in search().json()}
    assert client.get(barcode_url, headers=headers).status_code == 404


def test_barcode_falls_back_to_catalog_after_deleting_the_own_food(
    client, auth_headers, catalog_food
):
    headers = auth_headers()
    food_id = str(uuid7())
    url = f"/me/foods/{food_id}"
    created = client.put(url, headers=headers, json=own_food(barcode=CATALOG_BARCODE))
    assert created.status_code == 201
    barcode_url = f"/foods/barcode/{CATALOG_BARCODE}"
    assert client.get(barcode_url, headers=headers).json()["id"] == food_id
    assert client.delete(url, headers=headers).status_code == 204

    response = client.get(barcode_url, headers=headers)

    assert response.status_code == 200
    assert response.json()["id"] == catalog_food


@pytest.mark.parametrize(
    "change",
    [
        {"revision": 0},
        {"revision": 2_147_483_648},
        {"name_ar": None, "name_en": None},
        {"name_ar": "  "},
        {"name_en": "  "},
        {"name_en": "x" * 81},
        {"name_ar": "a\x00b"},
        {"calories": -0.1},
        {"calories": 900.1},
        {"protein": 100.1},
        {"carbs": -0.1},
        {"fat": 1.11},
        {"protein": 50, "carbs": 40, "fat": 10.1},
        {"barcode": "1234567"},
        {"barcode": "123456789012345"},
        {"barcode": "1234567a"},
        {"barcode": "12345678\n"},
    ],
)
def test_invalid_own_food_is_refused(client, auth_headers, change):
    response = client.put(
        f"/me/foods/{uuid7()}", headers=auth_headers(), json=own_food(**change)
    )
    assert response.status_code == 422


def test_english_only_food_accepts_range_edges_without_calorie_macro_rule(
    client, auth_headers
):
    body = own_food(
        name_ar=None,
        name_en="Rice",
        calories=900,
        protein=0,
        carbs=100,
        fat=0,
        barcode="12345678901234",
    )
    response = client.put(f"/me/foods/{uuid7()}", headers=auth_headers(), json=body)
    assert response.status_code == 201
    assert response.json()["calories"] == 900
    assert response.json()["barcode"] == "12345678901234"


def test_own_food_is_pulled_without_an_entry_only_when_changed(client, auth_headers):
    headers = auth_headers()
    food_id = str(uuid7())
    marker = client.get("/me/food-log/changes", headers=headers).json()["next_marker"]
    client.put(f"/me/foods/{food_id}", headers=headers, json=own_food())

    changed = client.get(
        "/me/food-log/changes", headers=headers, params={"since": marker}
    )
    assert [row["id"] for row in changed.json()["foods"]] == [food_id]

    now = datetime.now(UTC)
    engine = create_engine(Settings().database_url.get_secret_value())
    with engine.begin() as connection:
        connection.execute(
            text("UPDATE foods SET updated_at = :old WHERE id = :id"),
            {"old": now - timedelta(minutes=10), "id": food_id},
        )
    engine.dispose()
    unchanged = client.get(
        "/me/food-log/changes",
        headers=headers,
        params={"since": (now - timedelta(minutes=5)).isoformat()},
    )
    assert unchanged.json()["foods"] == []


def test_entry_cannot_use_another_trainees_new_food(client, auth_headers):
    owner, other = auth_headers(), auth_headers()
    food_id = str(uuid7())
    client.put(f"/me/foods/{food_id}", headers=owner, json=own_food())
    body = {
        "revision": 1,
        "food_id": food_id,
        "meal": "lunch",
        "diary_day": "2026-11-22",
        "grams": 100,
        "logged_at": "2026-11-22T12:00:00+00:00",
        "per_100g": {"calories": 170, "protein": 8, "carbs": 15, "fat": 9},
        "totals": {"calories": 170, "protein": 8, "carbs": 15, "fat": 9},
    }

    refused = client.put(f"/me/food-log/entries/{uuid7()}", headers=other, json=body)
    accepted = client.put(f"/me/food-log/entries/{uuid7()}", headers=owner, json=body)

    assert refused.status_code == 422
    assert refused.json()["detail"] == [
        {
            "type": "food_not_visible",
            "loc": ["body", "food_id"],
            "msg": "Food is not visible",
            "input": food_id,
        }
    ]
    assert accepted.status_code == 201
