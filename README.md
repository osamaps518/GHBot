# GHBot

A training and nutrition app for adults who train. A trainee gets daily calorie and macro targets, logs what they eat, and later logs workouts and asks an AI coach that answers from research. The app is Arabic first, with English, and Android only for now.

## Where it stands

Early development. Everything runs locally; nothing is deployed yet.

Works today:

- Sign in with a name (a development sign-in; real accounts come later).
- Enter your details and get daily targets, or set targets by hand.
- Search foods in Arabic or English, add your own foods, and log them to a diary with the day's totals next to your targets.
- Look at past days and move an entry to another day.
- The diary works without internet and syncs with the server when back online.

You can also scan barcodes, log everyday units and edit or delete your own foods. Training, progress and the coach are planned.

## What's where

- `backend/`: FastAPI and PostgreSQL.
- `mobile/`: the Flutter app.
- [Product requirements](docs/product.md) cover shipped and planned features.
- [System design](docs/design/README.md) traces current flows, security boundaries and tests.
- [Architecture decisions](docs/adr/) explain the trade-offs.
- `CONTRIBUTING.md`: how we work.

## Running it

You need Docker, [uv](https://docs.astral.sh/uv/getting-started/installation/), Flutter 3.47.7, and an Android emulator or phone.

```bash
docker compose up -d --wait
cd backend
cp .env.example .env
uv sync
uv run alembic upgrade head
uv run python -m ghbot.foods.seed
uv run uvicorn ghbot.main:create_app --factory --reload
```

Then, in a second terminal with the emulator running:

```bash
cd mobile
cp config.example.json config.json
flutter pub get
flutter run --dart-define-from-file=config.json
```

Details, checks and running on a real phone are in [backend/README.md](backend/README.md) and [mobile/README.md](mobile/README.md).

## License

The MIT license covers the code. The Open Food Facts file is under the ODbL: see [backend/seed/README.md](backend/seed/README.md).
