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

  /// Completes when the last queued transfer is done, see [_enqueue].
  Future<void> _transfers = Future.value();

  /// A sync that is queued but has not started yet.
  Future<ApiException?>? _queuedSync;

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
    return _enqueue(() => _sendCreate(item));
  }

  /// Fetches the server's list, merges it and sends the items created offline.
  ///
  /// Returns the error that stopped the sync, or null. Does nothing while no
  /// server is configured. Calls made while a sync is waiting share it.
  Future<ApiException?> sync() => _queuedSync ??= _enqueue(() {
    _queuedSync = null;
    return _sync();
  });

  Future<ApiException?> _sync() async {
    final api = _createApi();
    if (api == null) {
      return null;
    }
    try {
      _merge(await api.fetchItems());
      await _changed();
    } on ApiException catch (error) {
      return error;
    } finally {
      api.close();
    }

    final unsent = _items
        .where((item) => item.syncState == SyncState.pendingCreate)
        .toList();
    for (final item in unsent) {
      final error = await _sendCreate(item);
      // A refused item does not keep the others from being sent.
      if (error != null && error.kind != ApiErrorKind.rejected) {
        return error;
      }
    }
    return null;
  }

  /// Brings [_items] in line with the [server] list, in the server's order.
  ///
  /// The server wins for synced items; local changes not sent yet are kept.
  void _merge(List<ShoppingItem> server) {
    final rest = [..._items];
    final merged = <ShoppingItem>[];
    for (final remote in server) {
      var index = rest.indexWhere((item) => _isSame(item, remote));
      if (index < 0) {
        // An earlier create may have arrived although its response got lost,
        // or someone else added the same thing: adopt it instead of sending
        // a duplicate.
        index = rest.indexWhere(
          (item) =>
              item.syncState == SyncState.pendingCreate &&
              item.name == remote.name,
        );
        if (index >= 0) {
          rest[index]
            ..id = remote.id
            ..createDatetime = remote.createDatetime
            ..syncState = SyncState.synced;
        }
      }
      if (index < 0) {
        merged.add(remote);
        continue;
      }
      final local = rest.removeAt(index);
      if (local.syncState == SyncState.synced) {
        local.name = remote.name;
      }
      merged.add(local);
    }

    // What is left does not exist on the server (any more).
    final names = {
      for (final item in merged)
        if (item.syncState != SyncState.pendingDelete) item.name,
    };
    for (final item in rest) {
      switch (item.syncState) {
        case SyncState.synced || SyncState.pendingDelete:
          break; // Deleted on the server.
        case SyncState.rejected:
          merged.add(item);
        case SyncState.pendingCreate || SyncState.pendingUpdate:
          if (names.add(item.name)) {
            // Renamed here but deleted there: create it again rather than
            // losing what the user typed.
            merged.add(
              item
                ..id = 0
                ..createDatetime = ''
                ..syncState = SyncState.pendingCreate,
            );
          }
      }
    }
    _items = merged;
  }

  /// The server reuses the id of a deleted item, so the id alone is not enough.
  static bool _isSame(ShoppingItem local, ShoppingItem remote) =>
      local.id == remote.id && local.createDatetime == remote.createDatetime;

  /// Runs transfers one after the other. Otherwise a list fetched while an
  /// item is being created could contain it twice or not at all.
  Future<T> _enqueue<T>(Future<T> Function() transfer) {
    final result = _transfers.then((_) => transfer());
    _transfers = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Creates [item] on the server. The user may rename or delete it while the
  /// request is running, so the result is merged instead of overwriting that.
  Future<ApiException?> _sendCreate(ShoppingItem item) async {
    if (!_items.contains(item) || item.syncState != SyncState.pendingCreate) {
      return null; // Deleted or already sent while it was waiting.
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
    if (!_items.contains(item)) {
      // A sync removed it while the user was typing.
      await addItem(newName);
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
