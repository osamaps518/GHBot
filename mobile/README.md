# Mobile

Flutter app, Android only for now. Run commands from `mobile/` unless noted.

## Setup

1. Install Flutter **3.47.7** (stable). Use exactly this version: CI uses it, and other versions can format code differently.
2. Install Android Studio, or the Android command-line tools.
3. Run `flutter doctor` until everything is green (iOS and web items don't matter).
4. Start an emulator or connect a phone with USB debugging on.

```bash
cp config.example.json config.json
flutter pub get
flutter run --dart-define-from-file=config.json
```

Start the backend first (see `backend/README.md`). On first run:

1. Type any name on the sign-in screen. The same name gets you back to the same account and diary, even after a reinstall.
2. Fill in your details and tap **Calculate my targets**.
3. The app opens on today's diary. **Add food** under a meal searches for a food and logs it. **Targets** shows your targets, and **Edit my info** there changes your details.

To start over as a new user, clear the app's data or uninstall it, then sign in with a new name.

## Config

`config.json` holds the backend address and is not committed. Without it, the app stops at startup with an error.

- **Emulator:** keep `http://10.0.2.2:8000`. The emulator reaches your computer at `10.0.2.2`, not `localhost`.
- **Real phone:** use your computer's local network IP, for example `http://192.168.1.20:8000`. The phone and computer must be on the same Wi-Fi, and the backend must listen on all addresses:

  ```bash
  uv run uvicorn ghbot.main:create_app --factory --reload --host 0.0.0.0
  ```

  > **Warning:** this exposes the dev server, including `/dev/token`, to everyone on the network. Only do it on a network you trust.

Debug and profile builds allow HTTP. Release requires [HTTPS and a host](../docs/design/mobile-session.md#backup-and-transport).

## Text and layout

- No user-facing text in Dart code. Add each string to `lib/l10n/app_ar.arb` and `lib/l10n/app_en.arb`, then use it through `AppLocalizations.of(context)!`. `flutter pub get` or `flutter run` regenerates the Dart files next to them.
- Arabic is the gen-l10n template. Runtime locale order is separate. The app uses the first supported language (English or Arabic) in the phone's ordered preferences. English comes first in `supportedLocales` so empty or unsupported lists fall back to English. This replaced the Arabic fallback on 2026-10-24 (#7).
- Arabic is right to left. Use start/end (`EdgeInsetsDirectional`, `AlignmentDirectional`), never left/right.

## Theme

[The theme](lib/core/theme.dart) follows the phone’s light or dark mode.
The team chose charcoal and tangerine (D4) after a [first round](https://claude.ai/artifact/UGWE7vaMuokCjzQ5SWtoVk)
and [four palettes](https://claude.ai/artifact/TwvW9yF1VGMXTpqwUvvhNZ)
(#40, 2026-10-31). Dark orange and error colors follow the #51 mockups
(#59, 2026-11-24). Bundle Rubik for Arabic, English and Western digits
offline. Use static weights 400, 500 and 600 cut from the variable font
so Flutter weight selection works without runtime downloads.

- Take colors from `Theme.of(context).colorScheme`, and the targets card and macro colors from `TargetsColors.of(context)`.
- Take text styles from `Theme.of(context).textTheme`.
- No hex colors, `TextStyle(...)` or font names in screens.
- When a screen needs a widget the theme doesn't style yet, add its look to `lib/core/theme.dart` in the same PR.

## Database

The app keeps each user's profile, targets, logged foods and diary on the phone in a Drift (SQLite) database. Each module declares its tables (for example `profiles/profile_table.dart` and `food_log/entry_table.dart`); the database class is in `lib/core/database.dart`.

After changing a table or the database class, regenerate the `*.g.dart` files and commit them:

```bash
dart run build_runner build
```

Each schema version is exported to `drift_schemas/`, so upgrades on users' phones can be tested against it. After changing a table, bump `schemaVersion` in `lib/core/database.dart`, run this, and commit what it writes (the new schema file, the migration steps and the migration test):

```bash
dart run drift_dev make-migrations
```

## Checks

CI runs these on every PR that changes `mobile/`.

```bash
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --coverage
```

## Dependencies

Add one with `flutter pub add <package>` (or `flutter pub add --dev <package>` for tools). Commit `pubspec.yaml` and `pubspec.lock` together.
