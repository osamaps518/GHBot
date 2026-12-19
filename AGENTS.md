Rules for AI coding agents (and people) working on GHBot.

## Layout
- `backend/`: FastAPI app. One folder per module in `src/ghbot/`; a module's `__init__.py` is its public API.
- `mobile/`: Flutter app, Android only. Folders in `lib/` mirror the backend modules; `core/` holds what they share.
- Read the relevant [design](docs/design/README.md) and [ADRs](docs/adr/) before changing an area.
- Document each backend package export in its docstring and `__all__`. List each route with method, path and purpose. Import across modules through the package and directly within it.

## Running
- Setup, run and check commands are in `backend/README.md` and `mobile/README.md`.
- Backend tests need Postgres: `docker compose up -d --wait` from the repo root.
- The app won't start without `mobile/config.json`. Use Flutter 3.47.7 exactly.

## Branches, commits and PRs
- Follow [CONTRIBUTING.md](CONTRIBUTING.md) for branches, PR titles, closing issues and squash merges.
- Keep tool co-author trailers and generated-by footers out of commits and PRs.

## Arabic first (app)
- No user-facing text in Dart. Add every string to `lib/l10n/app_ar.arb` (the template) and `app_en.arb`; commit the generated files.
- Arabic text is Modern Standard Arabic (فصحى), not a dialect.
- Use start and end, never left and right: `EdgeInsetsDirectional`, `AlignmentDirectional`, `TextAlign.start`. Plain `EdgeInsets` only when both sides are equal.
- Numbers use Western digits (1850) in both languages.
- Colors and text styles come from the theme in `lib/core/theme.dart`.
- Check new screens in Arabic and English, light and dark.

## Domain rules
- Check [product requirements](docs/product.md) and the linked answers from Ahmad before changing fitness or nutrition rules. Never invent formulas, limits or safety rules. Flag conflicts and track requirements outside the issue separately.

## Libraries
- Before writing code that uses a language feature or library, check its docs with Context7 instead of relying on memory. Our versions may be newer than what you know: see backend/pyproject.toml and mobile/pubspec.yaml.

## Documentation
- Follow [Architecture and design](CONTRIBUTING.md#architecture-and-design). Document observable contracts in docstrings. Use (ADR-NNNN) for rationale and point to the relevant design section for a flow.
- Use docstrings instead of inline comments. An inline comment inside a Dart test body is fine because a `testWidgets` callback has no declaration for a doc comment.

## Before a PR
- Run the checks in the README of each part you changed (backend/README.md, mobile/README.md).
