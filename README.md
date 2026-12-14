# Sync Shopping List

This app based on flutter provides the functionality of a shoppinglist  
with synchronizing its items with a rest api.

This allows to use this app together with multiple persons sharing one
shopping list.

The REST API is provided by the separate backend project `syncshoppinglist-backend`.
Synchronization is not implemented yet; items are currently only kept in memory.

## Requirements

- Flutter 3.50 or newer (Dart SDK ^3.14.2)
- For Android builds: Android SDK (Gradle 9.5, Android Gradle Plugin 9.3, Java 17)

Supported platforms: Android (main target) and Web.

## Development

```bash
flutter pub get          # install dependencies
flutter run              # run on a connected Android device or emulator (or -d chrome)
flutter analyze          # lint
flutter test             # run tests
flutter build apk        # build Android APK
```
