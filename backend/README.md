# Backend

FastAPI and PostgreSQL. Run commands from `backend/` unless noted.

Use Python 3.14 and PostgreSQL 18 as in CI. Settings come from the
environment or `backend/.env`, with environment values taking priority.
Migrations run explicitly. The API connects lazily, so `/health` reports
process health only. See [database access](../docs/adr/ADR-0006-async-sqlalchemy.md).

## Setup

You need [uv](https://docs.astral.sh/uv/getting-started/installation/) and Docker. uv installs the right Python version by itself.

```bash
docker compose up -d --wait   # from the repo root: starts Postgres
cd backend
cp .env.example .env
uv sync
uv run alembic upgrade head
uv run uvicorn ghbot.main:create_app --factory --reload
```

Then open <http://127.0.0.1:8000/docs>.

For dev sign-in, call `POST /dev/token` there with `{"subject": "alice"}`, paste
the `access_token` into **Authorize**, then call `GET /me`. Tokens last 15 minutes.
The app requires `ENVIRONMENT=development` and `DEV_JWT_SECRET` from `.env.example`.

## Checks

CI runs these on every PR that changes `backend/`. The tests need Postgres running.

```bash
uv run ruff check .
uv run ruff format --check .
uv run mypy
uv run alembic upgrade head
uv run alembic check
uv run pytest --cov=ghbot
```

## Changing the database

Never change the database by hand. Instead:

1. Add or edit models (they inherit from `ghbot.database.Base`) and import them in `migrations/env.py`.
2. Run `uv run alembic revision --autogenerate -m "what changed"`.
3. Read the generated file and fix it if needed. Autogenerate misses some changes.
4. Run `uv run alembic upgrade head`.

Commit the model and its migration together.

## Loading catalog foods

Put curated CSV files in `seed/` as described in [seed/README.md](seed/README.md),
then run `uv run python -m ghbot.foods.seed` from `backend/`. The command checks
all files before writing and is safe to rerun. To load a different folder, pass
its path as the argument.

## Dependencies

Add one with `uv add <package>` (or `uv add --dev <package>` for tools). Commit `pyproject.toml` and `uv.lock` together.
