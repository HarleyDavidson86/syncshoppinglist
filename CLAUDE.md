# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Flutter shopping-list app (Flutter 3.50, Dart SDK ^3.14.2). The goal is to sync items with a REST API so several people can share one list. **The backend sync does not exist yet**: items live only in memory (see the `//TODO Send to backend` in `lib/services/item_service.dart`). Target platforms: Android (main target) and Web. There is no desktop target; do not add one.

## Commands

```bash
flutter pub get                 # install dependencies
flutter run                     # run on an Android device or emulator (or -d chrome)
flutter analyze                 # lint (flutter_lints via analysis_options.yaml)
flutter test                    # run tests
flutter test test/foo_test.dart # run a single test file
flutter test --plain-name "name" # run a single test by name
```

## Architecture

- `lib/main.dart` loads `SettingsService` before `runApp`. The `MaterialApp` rebuilds through a `ListenableBuilder` when settings change, and `themeMode` comes from the settings. `Home` is the start screen, and its app-bar button opens `Settings` (`lib/screens/settings/settings.dart`).
- **Settings** (`lib/services/settings_service.dart`): a `ChangeNotifier` that is passed down by constructor (no DI or provider). The theme mode and API base URL are stored in `shared_preferences`. The API key is stored in `flutter_secure_storage`, (Android Keystore; on Web it falls back to browser storage, which is not truly secret). The API URL is the server base without `/api/v1/...`, with trailing slashes removed.
- **State**: no state-management package. `_HomeState` (`lib/screens/home/home.dart`) owns a `ShoppingitemService` instance and wraps every service call in `setState`. Callbacks (`removeItemFromList`, `editItem`) are passed down to `ShoppingitemCard`.
- **Service** (`lib/services/item_service.dart`): an in-memory `List<ShoppingItem>`. `addItem` takes a name and ignores duplicates by name. `updateItem` is currently a no-op stub: edits work only because `Home` changes the `ShoppingItem` object in place. This service is where REST sync is meant to go.
- **Entity** (`lib/entities/shopping_item.dart`): a mutable class with `id`, `name`, `createDatetime` (string, same name as in the API). It has no serialization yet.
- Import `package:material_ui/material_ui.dart`, not the deprecated `package:flutter/material.dart`.
- **UI kit** (`lib/shared/`): use `StyledText` (optional `fontWeight`) / `StyledHeading` / `StyledTitle` / `StyledCaption` (small, muted, for ids and dates) (Google Fonts Kanit on top of theme text styles) instead of a bare `Text`. `InputDialog.show(context:, title:, ...)` returns `Future<String?>`: the trimmed, never empty input, or `null` on cancel. It is used for both adding and editing.
- **Theme** (`lib/theme.dart`): `lightTheme` and `darkTheme` are built from one `_buildTheme`. Colors that differ between the two modes live in `_Palette`, and the brand colors are in `AppColors`. In widgets, take colors from `Theme.of(context)` instead of `AppColors`, so light and dark mode both work.
- The UI text is German (e.g. "Einkaufsliste", "Abbruch").
