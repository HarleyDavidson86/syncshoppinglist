import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:syncshoppinglist/services/item_service.dart';
import 'package:syncshoppinglist/services/settings_service.dart';

/// Syncs the list without the user asking for it: on [start], when the app
/// comes back to the foreground, when the connection returns and when another
/// server or API key was entered.
///
/// Errors are not reported; the app bar shows what is still waiting.
class AutoSync {
  AutoSync({
    required this.items,
    required this.settings,
    Stream<List<ConnectivityResult>>? connectivity,
  }) : _connectivity = connectivity ?? Connectivity().onConnectivityChanged;

  final ShoppingitemService items;
  final SettingsService settings;
  final Stream<List<ConnectivityResult>> _connectivity;

  late final AppLifecycleListener _lifecycle;
  late final StreamSubscription<List<ConnectivityResult>> _subscription;
  late (String, String) _connection;
  bool _offline = false;

  void start() {
    _connection = (settings.apiUrl, settings.apiKey);
    settings.addListener(_settingsChanged);
    _lifecycle = AppLifecycleListener(onResume: _sync);
    _subscription = _connectivity.listen(_connectivityChanged);
    _sync();
  }

  void dispose() {
    settings.removeListener(_settingsChanged);
    _lifecycle.dispose();
    _subscription.cancel();
  }

  void _connectivityChanged(List<ConnectivityResult> results) {
    final offline = results.every((r) => r == ConnectivityResult.none);
    if (_offline && !offline) {
      _sync();
    }
    _offline = offline;
  }

  /// The settings also notify about the theme, which needs no sync.
  void _settingsChanged() {
    final connection = (settings.apiUrl, settings.apiKey);
    if (connection != _connection) {
      _connection = connection;
      _sync();
    }
  }

  void _sync() => unawaited(items.sync());
}
