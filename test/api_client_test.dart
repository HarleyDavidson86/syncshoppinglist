import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:syncshoppinglist/services/api_client.dart';

const _base = 'https://example.org/einkaufsliste';
const _key = 'test-key';

ApiClient _client(
  MockClientHandler handler, {
  Duration timeout = const Duration(seconds: 10),
}) => ApiClient(
  baseUrl: _base,
  apiKey: _key,
  client: MockClient(handler),
  timeout: timeout,
);

/// A JSON response encoded the way the backend sends it.
http.Response _json(Object? body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Map<String, dynamic> _item(int id, String name) => {
  'id': id,
  'name': name,
  'createDatetime': '2026-12-14 18:03:00',
};

TypeMatcher<ApiException> _apiError(ApiErrorKind kind, {int? status}) =>
    isA<ApiException>()
        .having((e) => e.kind, 'kind', kind)
        .having((e) => e.statusCode, 'statusCode', status);

void main() {
  group('requests', () {
    test('fetchItems sends GET with the API key and parses the list', () async {
      late http.Request sent;
      final client = _client((request) async {
        sent = request;
        return _json([_item(1, 'Milch'), _item(2, 'Käse')], 200);
      });

      final items = await client.fetchItems();

      expect(sent.method, 'GET');
      expect(sent.url.toString(), '$_base/api/v1/shoppingitems');
      expect(sent.headers['API-Key'], _key);
      expect(items.map((i) => i.name), ['Milch', 'Käse']);
      expect(items.map((i) => i.id), [1, 2]);
    });

    test('createItem posts only the name as UTF-8 JSON', () async {
      late http.Request sent;
      final client = _client((request) async {
        sent = request;
        return _json(_item(5, 'Käse'), 200);
      });

      final item = await client.createItem('Käse', localId: 'local-1');

      expect(sent.method, 'POST');
      expect(sent.url.toString(), '$_base/api/v1/shoppingitems');
      expect(sent.headers['Content-Type'], startsWith('application/json'));
      expect(jsonDecode(utf8.decode(sent.bodyBytes)), {'name': 'Käse'});
      expect(item.id, 5);
      expect(item.name, 'Käse');
      expect(item.localId, 'local-1');
    });

    test('updateItem puts the name to the item URL', () async {
      late http.Request sent;
      final client = _client((request) async {
        sent = request;
        return _json(_item(5, 'Bergkäse'), 200);
      });

      final item = await client.updateItem(5, 'Bergkäse');

      expect(sent.method, 'PUT');
      expect(sent.url.toString(), '$_base/api/v1/shoppingitems/5');
      expect(jsonDecode(sent.body), {'name': 'Bergkäse'});
      expect(item.name, 'Bergkäse');
    });

    test('deleteItem sends DELETE and accepts 204 without body', () async {
      late http.Request sent;
      final client = _client((request) async {
        sent = request;
        return http.Response('', 204);
      });

      await client.deleteItem(5);

      expect(sent.method, 'DELETE');
      expect(sent.url.toString(), '$_base/api/v1/shoppingitems/5');
    });

    test('decodes UTF-8 even without a charset in the response', () async {
      final client = _client(
        (_) async => http.Response.bytes(
          utf8.encode(jsonEncode([_item(1, 'Käse')])),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      expect((await client.fetchItems()).single.name, 'Käse');
    });
  });

  group('errors', () {
    test('401 is unauthorized and not retryable', () async {
      final client = _client(
        (_) async => _json({'error': 'Unauthorized'}, 401),
      );
      await expectLater(
        client.fetchItems(),
        throwsA(
          _apiError(ApiErrorKind.unauthorized, status: 401)
              .having((e) => e.message, 'message', 'Unauthorized')
              .having((e) => e.isRetryable, 'isRetryable', false),
        ),
      );
    });

    test('404 is notFound', () async {
      final client = _client((_) async => _json({'error': 'Not found'}, 404));
      await expectLater(
        client.deleteItem(9),
        throwsA(_apiError(ApiErrorKind.notFound, status: 404)),
      );
    });

    test('400 is rejected and not retryable', () async {
      final client = _client(
        (_) async => _json({'error': 'Field "name" must be 1-255 bytes'}, 400),
      );
      await expectLater(
        client.createItem(''),
        throwsA(
          _apiError(
            ApiErrorKind.rejected,
            status: 400,
          ).having((e) => e.isRetryable, 'isRetryable', false),
        ),
      );
    });

    test('500 is a retryable server error', () async {
      final client = _client((_) async => http.Response('oops', 500));
      await expectLater(
        client.fetchItems(),
        throwsA(
          _apiError(ApiErrorKind.server, status: 500)
              .having((e) => e.message, 'message', 'HTTP 500')
              .having((e) => e.isRetryable, 'isRetryable', true),
        ),
      );
    });

    test('a connection failure is a retryable network error', () async {
      final client = _client(
        (_) async => throw http.ClientException('Failed host lookup'),
      );
      await expectLater(
        client.createItem('Milch'),
        throwsA(
          _apiError(ApiErrorKind.network)
              .having((e) => e.isRetryable, 'isRetryable', true),
        ),
      );
    });

    test('a slow server is a network error after the timeout', () async {
      final client = _client((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return _json([], 200);
      }, timeout: const Duration(milliseconds: 20));
      await expectLater(
        client.fetchItems(),
        throwsA(_apiError(ApiErrorKind.network)),
      );
    });

    test('a body that is not JSON is a server error', () async {
      final client = _client(
        (_) async => http.Response('<html>Wartung</html>', 200),
      );
      await expectLater(
        client.fetchItems(),
        throwsA(_apiError(ApiErrorKind.server, status: 200)),
      );
    });

    test('an item with the wrong shape is a server error', () async {
      final client = _client((_) async => _json({'id': 'x'}, 200));
      await expectLater(
        client.createItem('Milch'),
        throwsA(_apiError(ApiErrorKind.server)),
      );
    });

    test('a list response that is not a list is a server error', () async {
      final client = _client((_) async => _json({'items': []}, 200));
      await expectLater(
        client.fetchItems(),
        throwsA(_apiError(ApiErrorKind.server)),
      );
    });
  });
}
