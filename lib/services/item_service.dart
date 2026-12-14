import 'package:flutter/foundation.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/services/local_item_store.dart';

/// The shopping list. Every change is applied and saved locally first and
/// marked with a [SyncState], so it can be sent to the server later.
class ShoppingitemService extends ChangeNotifier {
  ShoppingitemService({LocalItemStore? store})
    : _store = store ?? LocalItemStore();

  final LocalItemStore _store;
  List<ShoppingItem> _items = [];

  /// Items to show: everything except those waiting to be deleted.
  List<ShoppingItem> get items => List.unmodifiable(
    _items.where((item) => item.syncState != SyncState.pendingDelete),
  );

  /// Items that still have to be sent to the server.
  int get pendingCount =>
      _items.where((item) => item.syncState != SyncState.synced).length;

  Future<void> load() async {
    _items = await _store.load();
    notifyListeners();
  }

  /// Adds an item, unless a visible item with the same name exists.
  Future<void> addItem(String name) async {
    if (items.any((item) => item.name == name)) {
      return;
    }
    _items.add(ShoppingItem(name: name));
    await _changed();
  }

  Future<void> renameItem(ShoppingItem item, String newName) async {
    if (item.name == newName) {
      return;
    }
    item.name = newName;
    if (item.syncState == SyncState.synced) {
      item.syncState = SyncState.pendingUpdate;
    }
    await _changed();
  }

  /// Removes an item that never reached the server; otherwise marks it to be
  /// deleted there.
  Future<void> deleteItem(ShoppingItem item) async {
    if (item.syncState == SyncState.pendingCreate) {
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
