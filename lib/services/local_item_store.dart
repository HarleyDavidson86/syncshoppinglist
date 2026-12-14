import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';

/// Keeps the shopping list on the device, including items not yet synced.
///
/// The whole list is stored as one JSON string in shared_preferences, which
/// is plenty for a shopping list and works on Android and Web.
class LocalItemStore {
  LocalItemStore({SharedPreferencesAsync? prefs})
    : _prefs = prefs ?? SharedPreferencesAsync();

  static const _itemsKey = 'shoppingItems';

  final SharedPreferencesAsync _prefs;

  /// Returns the stored items, or an empty list if none or unreadable.
  Future<List<ShoppingItem>> load() async {
    final raw = await _prefs.getString(_itemsKey);
    if (raw == null) {
      return [];
    }
    try {
      return (jsonDecode(raw) as List)
          .map((json) => ShoppingItem.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (error) {
      debugPrint(
        'Stored shopping items are unreadable, starting empty: $error',
      );
      return [];
    }
  }

  Future<void> save(List<ShoppingItem> items) async {
    await _prefs.setString(
      _itemsKey,
      jsonEncode([for (final item in items) item.toJson()]),
    );
  }
}
