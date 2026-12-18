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

  /// Items whose latest change has not had its first transfer yet, with the
  /// number of such changes. See [_firstTry].
  final Map<ShoppingItem, int> _tryingFirst = {};

  /// Items to show: everything except those waiting to be deleted.
  List<ShoppingItem> get items => List.unmodifiable(
    _items.where((item) => item.syncState != SyncState.pendingDelete),
  );

  /// Items that still have to be sent to the server and whose first try
  /// failed or has not been made. A change still on its first try does not
  /// count yet, so the UI does not flash a warning for every change.
  int get pendingCount => _items
      .where(
        (item) =>
            item.syncState != SyncState.synced &&
            item.syncState != SyncState.rejected &&
            !_tryingFirst.containsKey(item),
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
    return _firstTry(
      item,
      () => _enqueue(() => _withApi((api) => _sendCreate(api, item))),
    );
  }

  /// Fetches the server's list, merges it and sends all pending changes.
  ///
  /// Returns the error that stopped the sync, or else the first refusal, or
  /// null. Does nothing while no server is configured. Calls made while a sync
  /// is waiting share it.
  Future<ApiException?> sync() => _queuedSync ??= _enqueue(() {
    _queuedSync = null;
    return _withApi(_sync);
  });

  /// Uses one [api] throughout: changes checked against one server's list must
  /// not be sent to another one if the settings change meanwhile.
  Future<ApiException?> _sync(ApiClient api) async {
    final List<ShoppingItem> server;
    try {
      server = await api.fetchItems();
    } on ApiException catch (error) {
      return error;
    }
    final serverNames = {for (final item in server) item.id: item.name};
    _merge(server);
    await _changed();

    ApiException? refusal;
    for (final item in [..._items]) {
      final error = switch (item.syncState) {
        SyncState.pendingCreate => await _sendCreate(api, item),
        SyncState.pendingUpdate => await _sendUpdate(
          api,
          item,
          serverNames[item.id],
        ),
        SyncState.pendingDelete => await _sendDelete(api, item),
        SyncState.synced || SyncState.rejected => null,
      };
      if (error == null) {
        continue;
      }
      // A refused change does not keep the others from being sent.
      if (error.kind != ApiErrorKind.rejected) {
        return error;
      }
      refusal ??= error;
    }
    return refusal;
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

  /// Runs [transfer] with a client for the current settings, if there is one.
  Future<ApiException?> _withApi(
    Future<ApiException?> Function(ApiClient api) transfer,
  ) async {
    final api = _createApi();
    if (api == null) {
      return null;
    }
    try {
      return await transfer(api);
    } finally {
      api.close();
    }
  }

  /// Creates [item] on the server. The user may rename or delete it while the
  /// request is running, so the result is merged instead of overwriting that.
  Future<ApiException?> _sendCreate(ApiClient api, ShoppingItem item) async {
    if (!_items.contains(item) || item.syncState != SyncState.pendingCreate) {
      return null; // Deleted or already sent while it was waiting.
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
    }
  }

  /// Renames [item] on the server, which calls it [serverName] so far.
  ///
  /// Only called right after a merge: the id alone may already belong to
  /// another item.
  Future<ApiException?> _sendUpdate(
    ApiClient api,
    ShoppingItem item,
    String? serverName,
  ) async {
    final sentName = item.name;
    // Renamed again or deleted while the request was running.
    bool changedAgain() =>
        item.syncState != SyncState.pendingUpdate || item.name != sentName;
    try {
      final updated = await api.updateItem(item.id, sentName);
      if (!changedAgain()) {
        item.name = updated.name;
        item.syncState = SyncState.synced;
        await _changed();
      }
      return null;
    } on ApiException catch (error) {
      if (changedAgain()) {
        // Outdated, but a broken connection still has to stop the sync.
        return error.isRetryable ? error : null;
      }
      switch (error.kind) {
        case ApiErrorKind.notFound:
          // Deleted there since the merge: create it again, as in [_merge].
          item.id = 0;
          item.createDatetime = '';
          item.syncState = SyncState.pendingCreate;
          await _changed();
          return _sendCreate(api, item);
        case ApiErrorKind.rejected:
          item.name = serverName ?? item.name;
          item.syncState = SyncState.synced;
          await _changed();
        case ApiErrorKind.network ||
            ApiErrorKind.server ||
            ApiErrorKind.unauthorized:
          break;
      }
      return error;
    }
  }

  /// Deletes [item] on the server. Like [_sendUpdate] only after a merge.
  Future<ApiException?> _sendDelete(ApiClient api, ShoppingItem item) async {
    try {
      await api.deleteItem(item.id);
    } on ApiException catch (error) {
      if (error.kind == ApiErrorKind.rejected) {
        // Show it again, because it stays on the server.
        item.syncState = SyncState.synced;
        await _changed();
      }
      if (error.kind != ApiErrorKind.notFound) {
        return error;
      }
    }
    _items.remove(item);
    await _changed();
    return null;
  }

  /// Renames an item locally and syncs. Returns the sync's error, if any; the
  /// new name then stays pending unless the server refused it.
  Future<ApiException?> renameItem(ShoppingItem item, String newName) async {
    if (item.name == newName) {
      return null;
    }
    if (!_items.contains(item)) {
      // A sync removed it while the user was typing.
      return addItem(newName);
    }
    item.name = newName;
    if (item.syncState == SyncState.synced) {
      item.syncState = SyncState.pendingUpdate;
    } else if (item.syncState == SyncState.rejected) {
      item.syncState = SyncState.pendingCreate;
    }
    return _firstTry(item, sync);
  }

  /// Removes an item that never reached the server; otherwise marks it to be
  /// deleted there. Then syncs and returns the sync's error, if any.
  Future<ApiException?> deleteItem(ShoppingItem item) async {
    if (item.syncState == SyncState.pendingCreate ||
        item.syncState == SyncState.rejected) {
      _items.remove(item);
    } else {
      item.syncState = SyncState.pendingDelete;
    }
    return _firstTry(item, sync);
  }

  /// Saves the change just made to [item] and runs [transfer], its first try
  /// to send it. Until that is done the item does not count in
  /// [pendingCount].
  Future<ApiException?> _firstTry(
    ShoppingItem item,
    Future<ApiException?> Function() transfer,
  ) async {
    _tryingFirst.update(item, (count) => count + 1, ifAbsent: () => 1);
    try {
      await _changed();
      return await transfer();
    } finally {
      final count = _tryingFirst.remove(item)!;
      if (count > 1) {
        _tryingFirst[item] = count - 1;
      }
      notifyListeners();
    }
  }

  Future<void> _changed() async {
    notifyListeners();
    await _store.save(_items);
  }
}
