import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/screens/home/shoppingitem_card.dart';
import 'package:syncshoppinglist/screens/settings/settings.dart';
import 'package:syncshoppinglist/services/api_client.dart';
import 'package:syncshoppinglist/services/item_service.dart';
import 'package:syncshoppinglist/services/settings_service.dart';
import 'package:syncshoppinglist/shared/input_dialog.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';

/// What to tell the user when a change could not be sent to the server.
String changeErrorMessage(ApiException error) => switch (error.kind) {
  ApiErrorKind.network => 'Keine Verbindung – wird später synchronisiert',
  ApiErrorKind.server => 'Serverfehler – wird später synchronisiert',
  ApiErrorKind.unauthorized => 'API-Key ungültig – bitte Einstellungen prüfen',
  ApiErrorKind.notFound =>
    'Server nicht gefunden – bitte API-Adresse in den Einstellungen prüfen',
  ApiErrorKind.rejected => 'Vom Server abgelehnt: ${error.message}',
};

/// What to tell the user when a sync they asked for failed.
String syncErrorMessage(ApiException error) => switch (error.kind) {
  ApiErrorKind.network => 'Keine Verbindung – Liste nicht aktualisiert',
  ApiErrorKind.server => 'Serverfehler – Liste nicht aktualisiert',
  ApiErrorKind.unauthorized ||
  ApiErrorKind.notFound => changeErrorMessage(error),
  ApiErrorKind.rejected => 'Vom Server abgelehnt: ${error.message}',
};

class Home extends StatefulWidget {
  const Home({super.key, required this.settings, required this.items});

  final SettingsService settings;
  final ShoppingitemService items;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  ShoppingitemService get service => widget.items;

  final _scrollController = ScrollController();

  /// Items already in the list at its last build. Any other item is new and
  /// animates in; those loaded at the start do not.
  late Set<String> _knownIds = _idsOf(service.items);

  static Set<String> _idsOf(List<ShoppingItem> items) => {
    for (final item in items) item.localId,
  };

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> addItemToList() async {
    final name = await InputDialog.show(
      context: context,
      title: "Neuer Eintrag",
    );
    if (name == null) {
      return;
    }
    final sending = service.addItem(name);
    // New items are on top: show it instead of adding it out of sight.
    if (_scrollController.hasClients) {
      unawaited(
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        ),
      );
    }
    final error = await sending;
    if (error != null && mounted) {
      _showMessage(changeErrorMessage(error));
    }
  }

  /// Syncs because the user asked for it, so failures are reported.
  Future<void> refresh() async {
    if (!widget.settings.isApiConfigured) {
      _showMessage('Kein Server eingerichtet – bitte Einstellungen prüfen');
      return;
    }
    final error = await service.sync();
    if (error != null && mounted) {
      _showMessage(syncErrorMessage(error));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Being offline is not reported here: ticking off many items in a shop
  /// without reception would show a warning each time. The cloud icon counts
  /// them.
  Future<void> removeItemFromList(ShoppingItem item) async {
    final error = await service.deleteItem(item);
    if (error != null && !error.isRetryable && mounted) {
      _showMessage(changeErrorMessage(error));
    }
  }

  Future<void> editItem(ShoppingItem item) async {
    final newName = await InputDialog.show(
      context: context,
      title: "Eintrag bearbeiten",
      initialValue: item.name,
    );
    if (newName == null) {
      return;
    }
    final error = await service.renameItem(item, newName);
    if (error != null && mounted) {
      _showMessage(changeErrorMessage(error));
    }
  }

  void openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => Settings(settings: widget.settings)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const StyledTitle("Einkaufsliste"),
        actions: [
          ListenableBuilder(
            listenable: service,
            builder: (context, _) {
              final pending = service.pendingCount;
              if (pending == 0) {
                return const SizedBox.shrink();
              }
              return IconButton(
                tooltip: '$pending nicht synchronisiert',
                icon: Badge.count(
                  count: pending,
                  child: const Icon(Icons.cloud_upload),
                ),
                onPressed: refresh,
              );
            },
          ),
          IconButton(
            tooltip: 'Einstellungen',
            icon: const Icon(Icons.settings),
            onPressed: openSettings,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: addItemToList,
        child: const StyledButtonText('+'),
      ),
      body: Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: service,
                builder: (context, _) {
                  // The service keeps the server's order, oldest first.
                  final items = service.items.reversed.toList();
                  final ids = _idsOf(items);
                  final newIds = ids.difference(_knownIds);
                  _knownIds = ids;
                  return RefreshIndicator(
                    onRefresh: refresh,
                    child: ListView.builder(
                      controller: _scrollController,
                      // Pulling must work on a short or empty list, too.
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: items.length,
                      // Keeps a card's state when its position changes.
                      // Otherwise an item arriving during the fade-out would
                      // cancel the delete.
                      findChildIndexCallback: (key) {
                        final index = items.indexWhere(
                          (item) => ValueKey(item.localId) == key,
                        );
                        return index < 0 ? null : index;
                      },
                      itemBuilder: (_, index) => ShoppingitemCard(
                        items[index],
                        key: ValueKey(items[index].localId),
                        removeItemFromList,
                        editItem,
                        animateIn: newIds.contains(items[index].localId),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
