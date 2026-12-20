# GHBot

At session start, read `docs/work-state.md` if present.

## Before editing
- Read the relevant [design](docs/design/README.md) and [ADRs](docs/adr/).
- For fitness or nutrition rules, check [product requirements](docs/product.md) and Ahmad's linked answers. Never invent formulas, limits or safety rules. Flag conflicts and track out-of-scope requirements separately.
- Before using a language feature or library, check its docs with Context7 for the versions in `backend/pyproject.toml` or `mobile/pubspec.yaml`.

## Backend
- FastAPI modules live in `backend/src/ghbot/`. Import across modules through the package and directly within a module.
- Document each public export in the package's `__init__.py` docstring and `__all__`. List each route's method, path and purpose.
- Backend tests need Postgres. Run `docker compose up -d --wait` from the repo root.

## Mobile
- Android only. Use Flutter 3.47.7 exactly and provide `mobile/config.json`. Under `mobile/lib/`, mirror backend modules and share code in `core/`.
- Put all user-facing text in `l10n/app_ar.arb` (template) and `l10n/app_en.arb`. Commit generated files.
- Use Modern Standard Arabic (فصحى). Use Western digits (1850) in both languages.
- Use start and end with `EdgeInsetsDirectional`, `AlignmentDirectional` and `TextAlign.start`. Use plain `EdgeInsets` only for equal horizontal insets.
- Take colors and text styles from `core/theme.dart`. Check new screens in Arabic and English, light and dark.

## Documentation and PRs
- Follow [CONTRIBUTING.md](CONTRIBUTING.md) for design records, branches, PR titles, closing issues and squash merges.
- Document contracts in docstrings. Use inline comments only inside Dart test bodies.
- See the [backend](backend/README.md) and [mobile](mobile/README.md) READMEs for setup. Run each changed part's checks before opening a PR.
