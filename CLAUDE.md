# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Flutter shopping-list app (Flutter 3.50, Dart SDK ^3.14.2). The goal is to sync items with a REST API so several people can share one list. Every change is applied locally first and then synced with the backend. Target platforms: Android (main target) and Web. There is no desktop target; do not add one.

## Commands

```bash
flutter pub get                 # install dependencies
flutter run                     # run on an Android device or emulator (or -d chrome)
flutter analyze                 # lint (flutter_lints via analysis_options.yaml)
flutter test                    # run tests
flutter test test/foo_test.dart # run a single test file
flutter test --plain-name "name" # run a single test by name
```

Tests that touch `shared_preferences` set `SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty()` in `setUp` (dev dependency `shared_preferences_platform_interface`).

## Release

- Application ID `de.omdriebigsgspann.einkaufsliste` (never change it), display name "Einkaufsliste". The app is distributed as an APK, not through the Play Store.
- Build with `flutter build apk --release --split-per-abi`; current phones need `app-arm64-v8a-release.apk`. Raise `version` in `pubspec.yaml` before each release, including the number after the `+`.
- Signing data comes from `android/key.properties` (gitignored: `storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Without it the release APK is unsigned. Never commit or print the file.

## Architecture

- `lib/main.dart` loads `SettingsService` and `ShoppingitemService` before `runApp` and passes both down to `Home`. The `MaterialApp` rebuilds through a `ListenableBuilder` when settings change, and `themeMode` comes from the settings. `Home` is the start screen, and its app-bar button opens `Settings` (`lib/screens/settings/settings.dart`).
- **Settings** (`lib/services/settings_service.dart`): a `ChangeNotifier` that is passed down by constructor (no DI or provider). The theme mode and API base URL are stored in `shared_preferences`. The API key is stored in `flutter_secure_storage`, (Android Keystore; on Web it falls back to browser storage, which is not truly secret). The API URL is the server base without `/api/v1/...`, with trailing slashes removed.
- **State**: no state-management package. Services are `ChangeNotifier`s passed down by constructor; `Home` rebuilds its list through a `ListenableBuilder` on `ShoppingitemService`. The service keeps the server's order (oldest first); `Home` shows it reversed, newest on top, and lets items that were not in its last build animate in. Callbacks (`removeItemFromList`, `editItem`) are passed down to `ShoppingitemCard`.
- **Service** (`lib/services/item_service.dart`): `ShoppingitemService` applies every change locally first, saves the whole list through `LocalItemStore` (one JSON string in `shared_preferences`) and marks it with a `SyncState` (`pendingCreate`, `rejected`, `pendingUpdate`, `pendingDelete`, `synced`). Deleting an unsent item removes it; deleting a synced one marks it `pendingDelete` and hides it from `items`. `addItem` ignores names already visible. `addItem` then sends the item and returns an `ApiException?` that `Home` shows as a SnackBar; a 4xx refusal sets `rejected` (not sent again until renamed). Renames and deletes made while the request runs are merged in `_sendCreate`. `sync()` fetches the list, merges it in `_merge` (server wins for synced items, unsent changes are kept, a pending create adopts a server item with the same name; items match by id *and* `createDatetime`, because the backend reuses ids) and then sends all pending changes. `renameItem` and `deleteItem` call `sync()` instead of sending directly: the fetch and merge right before guarantee that the id still belongs to the same item. A refused rename or delete is reverted to the server's state. All transfers run one at a time through `_enqueue`; keep new ones in it. `pendingCount` (the cloud icon in `Home`) leaves out items whose change is still on its first send (`_firstTry`), so the icon only appears once sending failed. The `ApiClient` comes from the `createApi` callback, per transfer, and is null while no server is configured.
- **Auto sync** (`lib/services/auto_sync.dart`): `AutoSync` calls `sync()` on app start, resume, regained connectivity (`connectivity_plus`) and changed API settings, silently. Pull-to-refresh and the cloud icon (pending count) in `Home` report errors in a SnackBar.
- **API** (`lib/services/api_client.dart`): `ApiClient(baseUrl:, apiKey:)` wraps the four endpoints with the `http` package and a 10 s timeout. It throws only `ApiException`, whose `kind` is `network`, `unauthorized` (401), `notFound` (404), `rejected` (other 4xx) or `server` (5xx, unreadable response); `isRetryable` is true for `network` and `server`. Tests mock HTTP with `MockClient` from `package:http/testing.dart`.
- **Entity** (`lib/entities/shopping_item.dart`): a mutable class with `id` (0 until the server assigned one), `name`, `createDatetime` (same names as in the API), plus a device-local `localId` and `syncState`. `fromApiJson`/`toApiJson` are the wire format (only `name` is sent); `fromJson`/`toJson` are the full local storage format.
- Import `package:material_ui/material_ui.dart`, not the deprecated `package:flutter/material.dart`.
- **UI kit** (`lib/shared/`): use `StyledText` (optional `fontWeight`) / `StyledHeading` / `StyledTitle` / `StyledCaption` (small, muted, for ids and dates) (Google Fonts Kanit on top of theme text styles) instead of a bare `Text`. Button labels use `StyledButtonText`, which keeps the color set by the button. `InputDialog.show(context:, title:, ...)` returns `Future<String?>`: the trimmed, never empty input, or `null` on cancel. It is used for both adding and editing.
- **Theme** (`lib/theme.dart`): `lightTheme` and `darkTheme` are built from one `_buildTheme`. Colors that differ between the two modes live in `_Palette`, and the brand colors are in `AppColors`. In widgets, take colors from `Theme.of(context)` instead of `AppColors`, so light and dark mode both work.
- The UI text is German (e.g. "Einkaufsliste", "Abbruch").
