import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:syncshoppinglist/entities/shopping_item.dart';

/// Why an API call failed.
enum ApiErrorKind {
  /// No connection, DNS failure, timeout or TLS problem.
  network,

  /// 401: the API key is wrong.
  unauthorized,

  /// 404: the item no longer exists on the server.
  notFound,

  /// Other 4xx, e.g. 400 for an invalid name: sending it again will not help.
  rejected,

  /// 5xx or a response the app cannot read.
  server,
}

class ApiException implements Exception {
  const ApiException(this.kind, this.message, {this.statusCode});

  final ApiErrorKind kind;
  final String message;

  /// The HTTP status, if a response arrived.
  final int? statusCode;

  /// Whether the same request may succeed later without changes.
  bool get isRetryable =>
      kind == ApiErrorKind.network || kind == ApiErrorKind.server;

  @override
  String toString() =>
      'ApiException(${kind.name}${statusCode == null ? '' : ', $statusCode'}): $message';
}

/// Talks to the shopping list backend at `<baseUrl>/api/v1/shoppingitems`.
///
/// Every method throws an [ApiException] on failure, never anything else.
class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.apiKey,
    http.Client? client,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client();

  /// Server address without `/api/v1/...` and without a trailing slash.
  final String baseUrl;
  final String apiKey;
  final http.Client _client;
  final Duration timeout;

  Future<List<ShoppingItem>> fetchItems() async {
    final json = await _send('GET', _itemsUri());
    if (json is! List) {
      throw const ApiException(ApiErrorKind.server, 'Expected a list of items');
    }
    return [for (final item in json) _parseItem(item)];
  }

  /// Creates an item and returns it with the server's id and date.
  Future<ShoppingItem> createItem(String name, {String? localId}) async {
    final json = await _send('POST', _itemsUri(), body: {'name': name});
    return _parseItem(json, localId: localId);
  }

  Future<ShoppingItem> updateItem(
    int id,
    String name, {
    String? localId,
  }) async {
    final json = await _send('PUT', _itemsUri(id), body: {'name': name});
    return _parseItem(json, localId: localId);
  }

  Future<void> deleteItem(int id) async {
    await _send('DELETE', _itemsUri(id));
  }

  /// Releases the underlying connection pool.
  void close() => _client.close();

  Uri _itemsUri([int? id]) =>
      Uri.parse('$baseUrl/api/v1/shoppingitems${id == null ? '' : '/$id'}');

  ShoppingItem _parseItem(Object? json, {String? localId}) {
    try {
      return ShoppingItem.fromApiJson(json, localId: localId);
    } on FormatException catch (error) {
      throw ApiException(ApiErrorKind.server, error.message);
    }
  }

  /// Sends a request and returns the decoded JSON body (null if empty).
  Future<Object?> _send(
    String method,
    Uri uri, {
    Map<String, dynamic>? body,
  }) async {
    final request = http.Request(method, uri)
      ..headers['API-Key'] = apiKey
      ..headers['Accept'] = 'application/json';
    if (body != null) {
      request
        ..headers['Content-Type'] = 'application/json; charset=utf-8'
        ..bodyBytes = utf8.encode(jsonEncode(body));
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(ApiErrorKind.network, 'Request timed out');
    } catch (error) {
      // ClientException, and on Android also Socket-/TLS exceptions.
      throw ApiException(ApiErrorKind.network, error.toString());
    }

    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      throw ApiException(
        _kindFor(status),
        _errorMessage(response) ?? 'HTTP $status',
        statusCode: status,
      );
    }
    if (response.bodyBytes.isEmpty) {
      return null;
    }
    try {
      // The backend sends UTF-8; decode the bytes so umlauts survive even if
      // a proxy drops the charset from the Content-Type.
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw ApiException(
        ApiErrorKind.server,
        'Response is not valid JSON',
        statusCode: status,
      );
    }
  }

  static ApiErrorKind _kindFor(int status) => switch (status) {
    401 => ApiErrorKind.unauthorized,
    404 => ApiErrorKind.notFound,
    >= 400 && < 500 => ApiErrorKind.rejected,
    _ => ApiErrorKind.server,
  };

  /// The backend's `{"error": "..."}` message, if there is one.
  static String? _errorMessage(http.Response response) {
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      return json is Map && json['error'] is String
          ? json['error'] as String
          : null;
    } catch (_) {
      return null;
    }
  }
}
