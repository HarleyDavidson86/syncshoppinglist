import 'package:flutter_test/flutter_test.dart';
import 'package:syncshoppinglist/services/settings_service.dart';

void main() {
  group('SettingsService.normalizeApiUrl', () {
    test('trims whitespace and trailing slashes', () {
      expect(SettingsService.normalizeApiUrl('  https://example.org//  '),
          'https://example.org');
    });
  });

  group('SettingsService.validateApiUrl', () {
    test('accepts empty input', () {
      expect(SettingsService.validateApiUrl(''), isNull);
    });

    test('accepts http and https addresses', () {
      expect(SettingsService.validateApiUrl('https://example.org'), isNull);
      expect(SettingsService.validateApiUrl('http://192.168.1.5:8080/'), isNull);
    });

    test('rejects addresses without scheme or host', () {
      expect(SettingsService.validateApiUrl('example.org'), isNotNull);
      expect(SettingsService.validateApiUrl('ftp://example.org'), isNotNull);
      expect(SettingsService.validateApiUrl('https://'), isNotNull);
    });
  });
}
