import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App settings, persisted on the device.
///
/// Theme mode and API address are stored with shared_preferences; the API key
/// goes to flutter_secure_storage (Android Keystore, browser storage on Web).
class SettingsService extends ChangeNotifier {
  SettingsService({
    SharedPreferencesAsync? prefs,
    FlutterSecureStorage? secureStorage,
  })  : _prefs = prefs ?? SharedPreferencesAsync(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static const _themeModeKey = 'themeMode';
  static const _apiUrlKey = 'apiUrl';
  static const _apiKeyKey = 'apiKey';

  final SharedPreferencesAsync _prefs;
  final FlutterSecureStorage _secureStorage;

  ThemeMode _themeMode = ThemeMode.system;
  String _apiUrl = '';
  String _apiKey = '';

  ThemeMode get themeMode => _themeMode;

  /// Base address of the backend, e.g. `https://example.org` (without `/api/v1/...`).
  String get apiUrl => _apiUrl;
  String get apiKey => _apiKey;

  bool get isApiConfigured => _apiUrl.isNotEmpty && _apiKey.isNotEmpty;

  Future<void> load() async {
    final storedMode = await _prefs.getString(_themeModeKey);
    _themeMode = ThemeMode.values.firstWhere(
      (mode) => mode.name == storedMode,
      orElse: () => ThemeMode.system,
    );
    _apiUrl = await _prefs.getString(_apiUrlKey) ?? '';
    _apiKey = await _secureStorage.read(key: _apiKeyKey) ?? '';
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    await _prefs.setString(_themeModeKey, mode.name);
  }

  Future<void> setApiConnection({
    required String apiUrl,
    required String apiKey,
  }) async {
    _apiUrl = normalizeApiUrl(apiUrl);
    _apiKey = apiKey.trim();
    notifyListeners();
    await _prefs.setString(_apiUrlKey, _apiUrl);
    if (_apiKey.isEmpty) {
      await _secureStorage.delete(key: _apiKeyKey);
    } else {
      await _secureStorage.write(key: _apiKeyKey, value: _apiKey);
    }
  }

  /// Trims whitespace and trailing slashes.
  static String normalizeApiUrl(String url) =>
      url.trim().replaceFirst(RegExp(r'/+$'), '');

  /// Returns an error message, or null if [url] is empty or a valid http(s) URL.
  static String? validateApiUrl(String url) {
    final normalized = normalizeApiUrl(url);
    if (normalized.isEmpty) {
      return null;
    }
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return 'Bitte eine gültige Adresse angeben (http:// oder https://)';
    }
    return null;
  }
}
