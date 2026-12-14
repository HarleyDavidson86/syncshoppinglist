import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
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
      expect(notified, 1);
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
}

ShoppingItem _syncedItem(String name, int id) => ShoppingItem(
  name: name,
  id: id,
  createDatetime: '2026-12-14 08:00:00',
  syncState: SyncState.synced,
);
