import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/services/api_client.dart';
import 'package:syncshoppinglist/services/auto_sync.dart';
import 'package:syncshoppinglist/services/item_service.dart';
import 'package:syncshoppinglist/services/local_item_store.dart';
import 'package:syncshoppinglist/services/settings_service.dart';

const _date = '2026-12-14 08:00:00';

/// A backend in memory. [before] runs before each request is handled and may
/// wait, throw or return a response of its own.
class _FakeServer {
  final List<Map<String, dynamic>> items = [];
  final List<String> requests = [];
  Future<http.Response?> Function(http.Request request)? before;

  void add(int id, String name, {String date = _date}) =>
      items.add({'id': id, 'name': name, 'createDatetime': date});

  List<Object?> get names => [for (final item in items) item['name']];

  Future<http.Response> handle(http.Request request) async {
    requests.add(request.method);
    final early = await before?.call(request);
    if (early != null) {
      return early;
    }
    if (request.method == 'GET') {
      return _json(items, 200);
    }
    if (request.method != 'POST') {
      final id = int.parse(request.url.pathSegments.last);
      final index = items.indexWhere((item) => item['id'] == id);
      if (index < 0) {
        return _json({'error': 'Item not found'}, 404);
      }
      if (request.method == 'DELETE') {
        items.removeAt(index);
        return http.Response('', 204);
      }
      items[index]['name'] = (jsonDecode(request.body) as Map)['name'];
      return _json(items[index], 200);
    }
    final ids = [0, for (final item in items) item['id'] as int];
    add(
      ids.reduce((a, b) => a > b ? a : b) + 1,
      (jsonDecode(request.body) as Map)['name'] as String,
    );
    return _json(items.last, 201);
  }

  static http.Response _json(Object body, int status) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

ShoppingItem _item(int id, String name, [SyncState state = SyncState.synced]) =>
    ShoppingItem(
      id: id,
      name: name,
      createDatetime: id == 0 ? '' : _date,
      syncState: state,
    );

void main() {
  late _FakeServer server;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    server = _FakeServer();
  });

  Future<ShoppingitemService> serviceWith(List<ShoppingItem> local) async {
    await LocalItemStore().save(local);
    final service = ShoppingitemService(
      createApi: () => ApiClient(
        baseUrl: 'https://example.org',
        apiKey: 'test-key',
        client: MockClient(server.handle),
      ),
    );
    await service.load();
    return service;
  }

  List<String> names(ShoppingitemService service) => [
    for (final item in service.items) item.name,
  ];

  group('sync', () {
    test('does nothing without a configured server', () async {
      await LocalItemStore().save([_item(1, 'Milch')]);
      final service = ShoppingitemService();
      await service.load();
      expect(await service.sync(), isNull);
      expect(names(service), ['Milch']);
    });

    test('takes over new, renamed and deleted items and saves them', () async {
      server
        ..add(1, 'Vollmilch')
        ..add(3, 'Käse');
      final service = await serviceWith([_item(1, 'Milch'), _item(2, 'Brot')]);
      expect(await service.sync(), isNull);
      expect(names(service), ['Vollmilch', 'Käse']);
      expect((await LocalItemStore().load()).map((i) => i.id), [1, 3]);
    });

    test('sends items created offline', () async {
      server.add(1, 'Milch');
      final service = await serviceWith([
        _item(0, 'Brot', SyncState.pendingCreate),
        _item(0, 'Eier', SyncState.pendingCreate),
      ]);
      expect(await service.sync(), isNull);
      expect(server.names, ['Milch', 'Brot', 'Eier']);
      expect(names(service), ['Milch', 'Brot', 'Eier']);
      expect(service.pendingCount, 0);
    });

    test('adopts a server item with the same name', () async {
      server.add(4, 'Brot');
      final service = await serviceWith([
        _item(0, 'Brot', SyncState.pendingCreate),
      ]);
      await service.sync();
      expect(server.requests, ['GET']);
      expect(service.items.single.id, 4);
      expect(service.items.single.syncState, SyncState.synced);
    });

    test('sends pending renames and deletes', () async {
      server
        ..add(1, 'Milch')
        ..add(2, 'Brot');
      final service = await serviceWith([
        _item(1, 'Hafermilch', SyncState.pendingUpdate),
        _item(2, 'Brot', SyncState.pendingDelete),
      ]);
      await service.sync();
      expect(names(service), ['Hafermilch']);
      expect(server.names, ['Hafermilch']);
      expect(service.pendingCount, 0);
    });

    test('keeps renames and deletes pending while offline', () async {
      server.before = (_) async => throw http.ClientException('offline');
      final service = await serviceWith([_item(1, 'Milch'), _item(2, 'Brot')]);
      final [milk, bread] = service.items;
      final renamed = await service.renameItem(milk, 'Hafermilch');
      expect(renamed?.kind, ApiErrorKind.network);
      final deleted = await service.deleteItem(bread);
      expect(deleted?.kind, ApiErrorKind.network);
      expect(names(service), ['Hafermilch']);
      expect(service.pendingCount, 2);
    });

    test('a stale delete spares a new item that got the same id', () async {
      server.add(2, 'Eier', date: '2026-12-15 09:00:00');
      final service = await serviceWith([_item(2, 'Brot')]);
      expect(await service.deleteItem(service.items.single), isNull);
      expect(server.names, ['Eier']);
      expect(names(service), ['Eier']);
    });

    test('copes with items deleted right after the fetch', () async {
      server
        ..add(1, 'Milch')
        ..add(2, 'Brot');
      final service = await serviceWith([
        _item(1, 'Hafermilch', SyncState.pendingUpdate),
        _item(2, 'Brot', SyncState.pendingDelete),
      ]);
      server.before = (request) async {
        if (request.method == 'PUT') {
          server.items.clear();
        }
        return null;
      };
      expect(await service.sync(), isNull);
      expect(server.requests, ['GET', 'PUT', 'POST', 'DELETE']);
      expect(names(service), ['Hafermilch']);
      expect(service.pendingCount, 0);
    });

    test('reverts a refused rename and delete', () async {
      server
        ..add(1, 'Milch')
        ..add(2, 'Brot');
      server.before = (request) async =>
          request.method == 'GET' ? null : http.Response('', 400);
      final service = await serviceWith([_item(1, 'Milch'), _item(2, 'Brot')]);
      final [milk, bread] = service.items;
      final renamed = await service.renameItem(milk, 'Hafermilch');
      expect(renamed?.kind, ApiErrorKind.rejected);
      final deleted = await service.deleteItem(bread);
      expect(deleted?.kind, ApiErrorKind.rejected);
      expect(names(service), ['Milch', 'Brot']);
      expect(service.pendingCount, 0);
    });

    test('a second rename during the request is sent, too', () async {
      server.add(1, 'Milch');
      final service = await serviceWith([_item(1, 'Milch')]);
      final item = service.items.single;
      Future<void>? second;
      server.before = (request) async {
        if (request.method == 'PUT') {
          second ??= service.renameItem(item, 'Sojamilch');
        }
        return null;
      };
      await service.renameItem(item, 'Hafermilch');
      await second;
      expect(server.names, ['Sojamilch']);
      expect(names(service), ['Sojamilch']);
      expect(service.pendingCount, 0);
    });

    test('forgets a pending delete once the item is gone', () async {
      final service = await serviceWith([
        _item(2, 'Brot', SyncState.pendingDelete),
      ]);
      await service.sync();
      expect(service.pendingCount, 0);
    });

    test('recreates an item renamed here but deleted there', () async {
      final service = await serviceWith([
        _item(2, 'Vollkornbrot', SyncState.pendingUpdate),
      ]);
      await service.sync();
      expect(server.names, ['Vollkornbrot']);
      expect(service.items.single.syncState, SyncState.synced);
    });

    test('does not mix up items when the server reuses an id', () async {
      server.add(2, 'Eier', date: '2026-12-15 09:00:00');
      final service = await serviceWith([
        _item(2, 'Brot', SyncState.pendingDelete),
      ]);
      await service.sync();
      expect(names(service), ['Eier']);
      expect(service.pendingCount, 0);
    });

    test('changes nothing if the list cannot be fetched', () async {
      server.before = (_) async => throw http.ClientException('offline');
      final service = await serviceWith([
        _item(1, 'Milch'),
        _item(0, 'Brot', SyncState.pendingCreate),
      ]);
      expect((await service.sync())?.kind, ApiErrorKind.network);
      expect(server.requests, ['GET']);
      expect(names(service), ['Milch', 'Brot']);
    });

    test('a refused item does not block the others or get resent', () async {
      server.before = (request) async =>
          request.body.contains('Brot') ? http.Response('', 400) : null;
      final service = await serviceWith([
        _item(0, 'Brot', SyncState.pendingCreate),
        _item(0, 'Eier', SyncState.pendingCreate),
      ]);
      expect((await service.sync())?.kind, ApiErrorKind.rejected);
      expect(await service.sync(), isNull);
      expect(server.names, ['Eier']);
      expect(server.requests, ['GET', 'POST', 'POST', 'GET']);
      expect(names(service), ['Eier', 'Brot']);
    });

    test('stops sending when the connection is lost', () async {
      server.before = (request) async => request.method == 'POST'
          ? throw http.ClientException('offline')
          : null;
      final service = await serviceWith([
        _item(0, 'Brot', SyncState.pendingCreate),
        _item(0, 'Eier', SyncState.pendingCreate),
      ]);
      expect((await service.sync())?.kind, ApiErrorKind.network);
      expect(server.requests, ['GET', 'POST']);
      expect(service.pendingCount, 2);
    });

    test('changes made while the list is fetched survive', () async {
      server
        ..add(1, 'Milch')
        ..add(2, 'Brot');
      final service = await serviceWith([_item(1, 'Milch'), _item(2, 'Brot')]);
      final started = Completer<void>();
      final release = Completer<void>();
      server.before = (_) async {
        if (!started.isCompleted) {
          started.complete();
          await release.future;
        }
        return null;
      };
      final syncing = service.sync();
      await started.future;
      final [milk, bread] = service.items;
      final renaming = service.renameItem(milk, 'Hafermilch');
      final deleting = service.deleteItem(bread);
      final adding = service.addItem('Eier');
      release.complete();
      await Future.wait([syncing, renaming, deleting, adding]);

      expect(names(service), ['Hafermilch', 'Eier']);
      expect(server.names, ['Hafermilch', 'Eier']);
      expect(service.pendingCount, 0);
    });

    test('calls made while a sync is waiting share it', () async {
      final service = await serviceWith([]);
      await Future.wait([service.sync(), service.sync(), service.sync()]);
      expect(server.requests, ['GET']);
      await service.sync();
      expect(server.requests, ['GET', 'GET']);
    });

    test('renaming an item that a sync removed adds it again', () async {
      final service = await serviceWith([_item(1, 'Milch')]);
      final item = service.items.single;
      await service.sync();
      expect(service.items, isEmpty);
      await service.renameItem(item, 'Hafermilch');
      expect(server.names, ['Hafermilch']);
    });
  });

  testWidgets('AutoSync reacts to its triggers', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = await serviceWith([]);
    final settings = SettingsService();
    final connectivity = StreamController<List<ConnectivityResult>>();
    final autoSync = AutoSync(
      items: service,
      settings: settings,
      connectivity: connectivity.stream,
    );
    Future<void> expectSyncs(int count) async {
      await tester.pump(const Duration(seconds: 1));
      expect(server.requests, hasLength(count));
    }

    autoSync.start();
    await expectSyncs(1);

    connectivity.add([ConnectivityResult.wifi]);
    await expectSyncs(1);
    connectivity.add([ConnectivityResult.none]);
    await expectSyncs(1);
    connectivity.add([ConnectivityResult.mobile]);
    await expectSyncs(2);

    await settings.setThemeMode(settings.themeMode);
    await expectSyncs(2);
    await settings.setApiConnection(apiUrl: 'https://b.example', apiKey: 'k');
    await expectSyncs(3);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await expectSyncs(4);

    autoSync.dispose();
    unawaited(connectivity.close());
  });
}
