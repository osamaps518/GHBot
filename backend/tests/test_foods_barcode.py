import json
from uuid import uuid7

import pytest
from sqlalchemy import create_engine, text

from ghbot.config import Settings


@pytest.fixture
def engine():
    engine = create_engine(Settings().database_url.get_secret_value())
    yield engine
    engine.dispose()


@pytest.fixture
def food_rows(engine):
    ids = []

    def add(name_ar, barcode, name_en=None, **values):
        food_id = uuid7()
        ids.append(food_id)
        with engine.begin() as connection:
            connection.execute(
                text("""
                    INSERT INTO foods (id, name_ar, name_en, other_names, source,
                                       source_id, barcode, calories, protein, carbs, fat,
                                       units, density)
                    VALUES (:id, :name_ar, :name_en, :other_names,
                            :source, :source_id, :barcode,
                            :calories, :protein, :carbs, :fat, CAST(:units AS jsonb), :density)
                """),
                {
                    "id": food_id,
                    "name_ar": name_ar,
                    "name_en": name_en,
                    "other_names": [],
                    "source": "regional",
                    "source_id": str(food_id),
                    "barcode": barcode,
                    "calories": values.get("calories", 100),
                    "protein": values.get("protein", 1),
                    "carbs": values.get("carbs", 2),
                    "fat": values.get("fat", 3),
                    "units": json.dumps(values.get("units", {})),
                    "density": values.get("density"),
                },
            )
        return str(food_id)

    yield add

    with engine.begin() as connection:
        connection.execute(text("DELETE FROM foods WHERE id = ANY(:ids)"), {"ids": ids})


def test_barcode_finds_a_catalog_food(client, auth_headers, food_rows):
    code = "2999000000017"
    food_id = food_rows(
        "بسكويت السمسم",
        code,
        "Sesame wafer",
        calories=123.45,
        protein=1.25,
        carbs=2.24,
        fat=3.35,
        units={"piece": 30.25},
        density=1.0345,
    )
    headers = auth_headers()
    search = client.get("/foods", params={"q": "Sesame wafer"}, headers=headers)
    assert search.status_code == 200
    expected = next(food for food in search.json() if food["id"] == food_id)

    response = client.get(f"/foods/barcode/{code}", headers=headers)

    assert response.status_code == 200
    assert response.json() == expected


@pytest.mark.parametrize(
    ("stored", "scanned"),
    [
        ("0299900000002", "299900000002"),
        ("299900000003", "0299900000003"),
    ],
)
def test_barcode_matches_the_12_and_13_digit_twins(
    client, auth_headers, food_rows, stored, scanned
):
    food_id = food_rows("بسكويت", stored)

    response = client.get(f"/foods/barcode/{scanned}", headers=auth_headers())

    assert response.status_code == 200
    assert response.json()["id"] == food_id
    assert response.json()["barcode"] == stored


def test_barcode_unknown_is_404(client, auth_headers):
    response = client.get("/foods/barcode/299900000004", headers=auth_headers())

    assert response.status_code == 404
    assert response.json() == {"detail": "Food not found"}


@pytest.mark.parametrize("code", ["1234567", "123456789012345", "12345678a"])
def test_barcode_must_be_8_to_14_digits(client, auth_headers, code):
    response = client.get(f"/foods/barcode/{code}", headers=auth_headers())

    assert response.status_code == 422


def test_barcode_requires_sign_in(client):
    assert client.get("/foods/barcode/2999000000017").status_code == 401
