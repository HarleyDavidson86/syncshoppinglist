import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/screens/home/shoppingitem_card.dart';
import 'package:syncshoppinglist/screens/settings/settings.dart';
import 'package:syncshoppinglist/services/api_client.dart';
import 'package:syncshoppinglist/services/item_service.dart';
import 'package:syncshoppinglist/services/settings_service.dart';
import 'package:syncshoppinglist/shared/input_dialog.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';

/// What to tell the user when a new item could not be sent to the server.
String addErrorMessage(ApiException error) => switch (error.kind) {
  ApiErrorKind.network => 'Keine Verbindung – wird später synchronisiert',
  ApiErrorKind.server => 'Serverfehler – wird später synchronisiert',
  ApiErrorKind.unauthorized =>
    'API-Key ungültig – bitte Einstellungen prüfen',
  ApiErrorKind.notFound =>
    'Server nicht gefunden – bitte API-Adresse in den Einstellungen prüfen',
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

  Future<void> addItemToList() async {
    final name = await InputDialog.show(
      context: context,
      title: "Neuer Eintrag",
    );
    if (name == null) {
      return;
    }
    final error = await service.addItem(name);
    if (error != null && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(addErrorMessage(error))));
    }
  }

  Future<void> removeItemFromList(ShoppingItem item) =>
      service.deleteItem(item);

  Future<void> editItem(ShoppingItem item) async {
    final newName = await InputDialog.show(
      context: context,
      title: "Eintrag bearbeiten",
      initialValue: item.name,
    );
    if (newName != null) {
      await service.renameItem(item, newName);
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
          IconButton(
            tooltip: 'Einstellungen',
            icon: const Icon(Icons.settings),
            onPressed: openSettings,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: addItemToList,
        child: const StyledText('+'),
      ),
      body: Container(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Expanded(
              child: ListenableBuilder(
                listenable: service,
                builder: (context, _) {
                  final items = service.items;
                  return ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, index) => ShoppingitemCard(
                      items[index],
                      removeItemFromList,
                      editItem,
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
