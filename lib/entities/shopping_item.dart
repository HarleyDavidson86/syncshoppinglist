import 'dart:math';

/// Where an item stands relative to the server.
enum SyncState {
  /// Matches the server.
  synced,

  /// Created locally, not yet sent; [ShoppingItem.id] is still 0.
  pendingCreate,

  /// Created locally, but the server refused it (e.g. name too long). Not sent
  /// again until it is renamed; [ShoppingItem.id] is still 0.
  rejected,

  /// Renamed locally, the server still has the old name.
  pendingUpdate,

  /// Deleted locally, still on the server. Hidden from the list.
  pendingDelete,
}

class ShoppingItem {
  ShoppingItem({
    String? localId,
    required this.name,
    this.id = 0,
    this.createDatetime = '',
    this.syncState = SyncState.pendingCreate,
  }) : localId = localId ?? _newLocalId();

  /// Builds an item from the API shape
  /// `{"id": int, "name": string, "createDatetime": "Y-m-d H:i:s"}`.
  ///
  /// Throws a [FormatException] if a field is missing or has the wrong type.
  factory ShoppingItem.fromApiJson(Object? json, {String? localId}) {
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Item is not a JSON object');
    }
    final id = json['id'];
    final name = json['name'];
    final createDatetime = json['createDatetime'];
    if (id is! int || name is! String || createDatetime is! String) {
      throw FormatException('Unexpected item shape: $json');
    }
    return ShoppingItem(
      localId: localId,
      id: id,
      name: name,
      createDatetime: createDatetime,
      syncState: SyncState.synced,
    );
  }

  /// Reads an item written by [toJson] (local storage, not the API).
  factory ShoppingItem.fromJson(Map<String, dynamic> json) {
    return ShoppingItem(
      localId: json['localId'] as String,
      id: json['id'] as int,
      name: json['name'] as String,
      createDatetime: json['createDatetime'] as String,
      syncState: SyncState.values.byName(json['syncState'] as String),
    );
  }

  /// Identifies the item on this device, also before the server assigned [id].
  final String localId;

  /// Assigned by the server; 0 until the item was created there.
  int id;
  String name;

  /// Assigned by the server as `Y-m-d H:i:s`; empty until then.
  String createDatetime;
  SyncState syncState;

  /// Full state for local storage, including [localId] and [syncState].
  Map<String, dynamic> toJson() => {
    'localId': localId,
    'id': id,
    'name': name,
    'createDatetime': createDatetime,
    'syncState': syncState.name,
  };

  /// Request body for creating or renaming the item: only the name is sent.
  Map<String, dynamic> toApiJson() => {'name': name};

  static final _random = Random();

  static String _newLocalId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-'
      '${_random.nextInt(0x7fffffff).toRadixString(36)}';
}
