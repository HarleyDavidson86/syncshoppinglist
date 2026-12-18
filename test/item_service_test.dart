import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/screens/home/home.dart';
import 'package:syncshoppinglist/services/api_client.dart';
import 'package:syncshoppinglist/services/item_service.dart';
import 'package:syncshoppinglist/services/local_item_store.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('ShoppingItem', () {
    test('reads the API shape as a synced item', () {
      final item = ShoppingItem.fromApiJson({
        'id': 12,
        'name': 'Käse',
        'createDatetime': '2026-12-14 18:03:00',
      }, localId: 'abc');
      expect(item.id, 12);
      expect(item.name, 'Käse');
      expect(item.createDatetime, '2026-12-14 18:03:00');
      expect(item.syncState, SyncState.synced);
      expect(item.localId, 'abc');
    });

    test('rejects an API item with missing or wrong fields', () {
      expect(
        () => ShoppingItem.fromApiJson({'id': '12', 'name': 'Käse'}),
        throwsFormatException,
      );
      expect(() => ShoppingItem.fromApiJson([]), throwsFormatException);
    });

    test('sends only the name to the API', () {
      expect(ShoppingItem(name: 'Milch', id: 3).toApiJson(), {'name': 'Milch'});
    });

    test('survives a round trip through local JSON', () {
      final item = ShoppingItem(
        name: 'Brot',
        id: 4,
        createDatetime: '2026-12-14 08:00:00',
        syncState: SyncState.pendingUpdate,
      );
      final copy = ShoppingItem.fromJson(item.toJson());
      expect(copy.toJson(), item.toJson());
    });

    test('new items get distinct local ids', () {
      expect(
        ShoppingItem(name: 'a').localId,
        isNot(ShoppingItem(name: 'a').localId),
      );
    });
  });

  group('LocalItemStore', () {
    test('returns an empty list when nothing is stored', () async {
      expect(await LocalItemStore().load(), isEmpty);
    });

    test('loads what it saved', () async {
      final store = LocalItemStore();
      await store.save([ShoppingItem(name: 'Milch')]);
      final loaded = await store.load();
      expect(loaded.single.name, 'Milch');
      expect(loaded.single.syncState, SyncState.pendingCreate);
    });

    test('starts empty if the stored data is unreadable', () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'shoppingItems': 'not json',
          });
      expect(await LocalItemStore().load(), isEmpty);
    });
  });

  group('ShoppingitemService', () {
    late ShoppingitemService service;

    setUp(() async {
      service = ShoppingitemService();
      await service.load();
    });

    Future<ShoppingitemService> reloaded() async {
      final fresh = ShoppingitemService();
      await fresh.load();
      return fresh;
    }

    test('adds items as pending and keeps them after a restart', () async {
      await service.addItem('Milch');
      final restarted = await reloaded();
      expect(restarted.items.single.name, 'Milch');
      expect(restarted.items.single.syncState, SyncState.pendingCreate);
      expect(restarted.pendingCount, 1);
    });

    test('ignores a name that is already on the list', () async {
      await service.addItem('Milch');
      await service.addItem('Milch');
      expect(service.items, hasLength(1));
    });

    test('notifies listeners on changes', () async {
      var notified = 0;
      service.addListener(() => notified++);
      await service.addItem('Milch');
      expect(notified, greaterThan(0));
    });

    test('deleting an unsent item removes it completely', () async {
      await service.addItem('Milch');
      await service.deleteItem(service.items.single);
      expect(service.items, isEmpty);
      expect(service.pendingCount, 0);
    });

    test(
      'deleting a synced item hides it until the server deleted it',
      () async {
        final synced = _syncedItem('Brot', 7);
        await LocalItemStore().save([synced]);
        await service.load();

        await service.deleteItem(service.items.single);
        expect(service.items, isEmpty);
        expect(service.pendingCount, 1);
        final restarted = await reloaded();
        expect(restarted.items, isEmpty);
        expect(restarted.pendingCount, 1);
      },
    );

    test('a deleted name can be added again', () async {
      await LocalItemStore().save([_syncedItem('Brot', 7)]);
      await service.load();
      await service.deleteItem(service.items.single);
      await service.addItem('Brot');
      expect(service.items.single.syncState, SyncState.pendingCreate);
    });

    test('renaming a synced item marks it as changed', () async {
      await LocalItemStore().save([_syncedItem('Brot', 7)]);
      await service.load();
      await service.renameItem(service.items.single, 'Vollkornbrot');
      final restarted = await reloaded();
      expect(restarted.items.single.name, 'Vollkornbrot');
      expect(restarted.items.single.syncState, SyncState.pendingUpdate);
    });

    test('renaming an unsent item keeps it a pending create', () async {
      await service.addItem('Brot');
      await service.renameItem(service.items.single, 'Vollkornbrot');
      expect(service.items.single.syncState, SyncState.pendingCreate);
    });
  });

  group('sending new items', () {
    Future<ShoppingitemService> serviceWith(MockClientHandler handler) async {
      final service = ShoppingitemService(
        createApi: () => ApiClient(
          baseUrl: 'https://example.org',
          apiKey: 'test-key',
          client: MockClient(handler),
        ),
      );
      await service.load();
      return service;
    }

    http.Response created(String name) => http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'id': 5,
          'name': name,
          'createDatetime': '2026-12-15 10:00:00',
        }),
      ),
      201,
    );

    Future<List<ShoppingItem>> stored() => LocalItemStore().load();

    test('takes over the id and date from the server', () async {
      final service = await serviceWith((_) async => created('Käse'));
      expect(await service.addItem('Käse'), isNull);
      final item = (await stored()).single;
      expect(item.id, 5);
      expect(item.createDatetime, '2026-12-15 10:00:00');
      expect(item.syncState, SyncState.synced);
      expect(service.pendingCount, 0);
    });

    test('saves the item before sending it', () async {
      late List<ShoppingItem> storedWhileSending;
      final service = await serviceWith((_) async {
        storedWhileSending = await stored();
        return created('Milch');
      });
      await service.addItem('Milch');
      expect(storedWhileSending.single.syncState, SyncState.pendingCreate);
    });

    test('does not send a name that is already on the list', () async {
      var requests = 0;
      final service = await serviceWith((_) async {
        requests++;
        return created('Milch');
      });
      await service.addItem('Milch');
      expect(await service.addItem('Milch'), isNull);
      expect(requests, 1);
    });

    for (final (status, kind) in [
      (500, ApiErrorKind.server),
      (401, ApiErrorKind.unauthorized),
      (404, ApiErrorKind.notFound),
    ]) {
      test('keeps the item pending after HTTP $status', () async {
        final service = await serviceWith(
          (_) async => http.Response('', status),
        );
        expect((await service.addItem('Milch'))?.kind, kind);
        expect((await stored()).single.syncState, SyncState.pendingCreate);
      });
    }

    test('keeps the item pending without a connection', () async {
      final service = await serviceWith(
        (_) async => throw http.ClientException('offline'),
      );
      expect((await service.addItem('Milch'))?.kind, ApiErrorKind.network);
      expect((await stored()).single.syncState, SyncState.pendingCreate);
      expect(service.pendingCount, 1);
    });

    test('a refused item is not pending until it is renamed', () async {
      final service = await serviceWith((_) async => http.Response('', 400));
      expect((await service.addItem('Milch'))?.kind, ApiErrorKind.rejected);
      expect((await stored()).single.syncState, SyncState.rejected);
      expect(service.pendingCount, 0);

      await service.renameItem(service.items.single, 'Brot');
      expect(service.items.single.syncState, SyncState.pendingCreate);
    });

    test('a refused item can be deleted locally', () async {
      final service = await serviceWith((_) async => http.Response('', 400));
      await service.addItem('Milch');
      await service.deleteItem(service.items.single);
      expect(await stored(), isEmpty);
    });

    group('while the request is running', () {
      late Completer<http.Response> response;
      late ShoppingitemService service;
      late Future<ApiException?> adding;

      setUp(() async {
        response = Completer();
        final sent = Completer<void>();
        service = await serviceWith((_) {
          sent.complete();
          return response.future;
        });
        adding = service.addItem('Brot');
        await sent.future;
      });

      test('the new item counts as pending only once sending failed', () async {
        expect(service.pendingCount, 0);
        response.complete(http.Response('', 500));
        await adding;
        expect(service.pendingCount, 1);
      });

      test('a rename is kept as a pending update', () async {
        unawaited(service.renameItem(service.items.single, 'Vollkornbrot'));
        response.complete(created('Brot'));
        await adding;
        final item = (await stored()).single;
        expect(item.name, 'Vollkornbrot');
        expect(item.id, 5);
        expect(item.syncState, SyncState.pendingUpdate);
      });

      test('a deletion is kept as a pending delete', () async {
        unawaited(service.deleteItem(service.items.single));
        response.complete(created('Brot'));
        await adding;
        expect(service.items, isEmpty);
        final item = (await stored()).single;
        expect(item.id, 5);
        expect(item.syncState, SyncState.pendingDelete);
      });

      test('a failure of a deleted item is not reported', () async {
        unawaited(service.deleteItem(service.items.single));
        response.complete(http.Response('', 500));
        expect(await adding, isNull);
        expect(await stored(), isEmpty);
      });
    });
  });

  test('every error kind has a fitting message', () {
    String message(ApiErrorKind kind) =>
        changeErrorMessage(ApiException(kind, 'Name zu lang'));
    expect(message(ApiErrorKind.network), contains('später synchronisiert'));
    expect(message(ApiErrorKind.server), contains('später synchronisiert'));
    expect(message(ApiErrorKind.unauthorized), contains('Einstellungen'));
    expect(message(ApiErrorKind.notFound), contains('Einstellungen'));
    expect(message(ApiErrorKind.rejected), contains('Name zu lang'));
  });
}

ShoppingItem _syncedItem(String name, int id) => ShoppingItem(
  name: name,
  id: id,
  createDatetime: '2026-12-14 08:00:00',
  syncState: SyncState.synced,
);
