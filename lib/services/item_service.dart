import 'package:flutter/foundation.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/services/api_client.dart';
import 'package:syncshoppinglist/services/local_item_store.dart';

/// The shopping list. Every change is applied and saved locally first and
/// marked with a [SyncState], so it can be sent to the server later.
class ShoppingitemService extends ChangeNotifier {
  /// [createApi] is called for every transfer, so changed settings apply at
  /// once. It returns null while no server is configured; the list then stays
  /// on the device.
  ShoppingitemService({LocalItemStore? store, ApiClient? Function()? createApi})
    : _store = store ?? LocalItemStore(),
      _createApi = createApi ?? (() => null);

  final LocalItemStore _store;
  final ApiClient? Function() _createApi;
  List<ShoppingItem> _items = [];

  /// Items to show: everything except those waiting to be deleted.
  List<ShoppingItem> get items => List.unmodifiable(
    _items.where((item) => item.syncState != SyncState.pendingDelete),
  );

  /// Items that still have to be sent to the server.
  int get pendingCount => _items
      .where(
        (item) =>
            item.syncState != SyncState.synced &&
            item.syncState != SyncState.rejected,
      )
      .length;

  Future<void> load() async {
    _items = await _store.load();
    notifyListeners();
  }

  /// Adds an item, unless a visible item with the same name exists, and sends
  /// it to the server.
  ///
  /// The item is kept locally even if sending fails; the error is returned so
  /// the UI can report it.
  Future<ApiException?> addItem(String name) async {
    if (items.any((item) => item.name == name)) {
      return null;
    }
    final item = ShoppingItem(name: name);
    _items.add(item);
    await _changed();
    return _sendCreate(item);
  }

  /// Creates [item] on the server. The user may rename or delete it while the
  /// request is running, so the result is merged instead of overwriting that.
  Future<ApiException?> _sendCreate(ShoppingItem item) async {
    if (!_items.contains(item)) {
      return null; // Deleted while it was being saved.
    }
    final api = _createApi();
    if (api == null) {
      return null;
    }
    final sentName = item.name;
    try {
      final created = await api.createItem(sentName, localId: item.localId);
      item.id = created.id;
      item.createDatetime = created.createDatetime;
      if (!_items.contains(item)) {
        // Deleted meanwhile: now it has to be deleted on the server, too.
        item.syncState = SyncState.pendingDelete;
        _items.add(item);
      } else if (item.name != sentName) {
        item.syncState = SyncState.pendingUpdate;
      } else {
        item.name = created.name;
        item.syncState = SyncState.synced;
      }
      await _changed();
      return null;
    } on ApiException catch (error) {
      if (!_items.contains(item)) {
        return null;
      }
      if (error.kind == ApiErrorKind.rejected && item.name == sentName) {
        item.syncState = SyncState.rejected;
        await _changed();
      }
      return error;
    } finally {
      api.close();
    }
  }

  Future<void> renameItem(ShoppingItem item, String newName) async {
    if (item.name == newName) {
      return;
    }
    item.name = newName;
    if (item.syncState == SyncState.synced) {
      item.syncState = SyncState.pendingUpdate;
    } else if (item.syncState == SyncState.rejected) {
      item.syncState = SyncState.pendingCreate;
    }
    await _changed();
  }

  /// Removes an item that never reached the server; otherwise marks it to be
  /// deleted there.
  Future<void> deleteItem(ShoppingItem item) async {
    if (item.syncState == SyncState.pendingCreate ||
        item.syncState == SyncState.rejected) {
      _items.remove(item);
    } else {
      item.syncState = SyncState.pendingDelete;
    }
    await _changed();
  }

  Future<void> _changed() async {
    notifyListeners();
    await _store.save(_items);
  }
}
