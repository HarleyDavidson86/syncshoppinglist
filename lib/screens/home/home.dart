import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/screens/home/shoppingitem_card.dart';
import 'package:syncshoppinglist/screens/settings/settings.dart';
import 'package:syncshoppinglist/services/item_service.dart';
import 'package:syncshoppinglist/services/settings_service.dart';
import 'package:syncshoppinglist/shared/input_dialog.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';

class Home extends StatefulWidget {
  const Home({super.key, required this.settings});

  final SettingsService settings;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  ShoppingitemService service = ShoppingitemService();

  void addItemToList() async {
    var result = await InputDialog.show(
      context: context,
      title: "Neuer Eintrag",
    );
    if (result != null) {
      setState(() {
        service.addItem(result);
      });
    }
  }

  void removeItemFromList(ShoppingItem item) {
    setState(() {
      service.deleteItem(item);
    });
  }

  void editItem(ShoppingItem item) {
    InputDialog.show(
      context: context,
      title: "Eintrag bearbeiten",
      initialValue: item.name,
    ).then((newName) {
      if (newName != null) {
        setState(() {
          item.name = newName;
          service.updateItem(item);
        });
      }
    });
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
              child: ListView.builder(
                itemBuilder: (_, index) {
                  return ShoppingitemCard(
                    service.getItemAtIndex(index),
                    removeItemFromList,
                    editItem,
                  );
                },
                itemCount: service.itemCount,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
