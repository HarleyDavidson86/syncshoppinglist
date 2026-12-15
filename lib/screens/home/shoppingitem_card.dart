import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';

class ShoppingitemCard extends StatelessWidget {
  const ShoppingitemCard(
    this.item,
    this.deleteItem,
    this.editItem, {
    super.key,
  });

  final ShoppingItem item;
  final Function(ShoppingItem) deleteItem;
  final Function(ShoppingItem) editItem;

  /// "#12 · 14.12.2026 18:03", or a hint while the server has not
  /// assigned an id yet.
  String get _serverInfo {
    if (item.syncState == SyncState.rejected) {
      return 'vom Server abgelehnt';
    }
    if (item.id == 0) {
      return 'nicht synchronisiert';
    }
    final created = DateTime.tryParse(item.createDatetime);
    if (created == null) {
      return '#${item.id}';
    }
    String two(int n) => n.toString().padLeft(2, '0');
    return '#${item.id} · ${two(created.day)}.${two(created.month)}.${created.year} '
        '${two(created.hour)}:${two(created.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        editItem(item);
      },
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StyledText(item.name, fontWeight: FontWeight.w500),
                    const SizedBox(height: 4),
                    StyledCaption(_serverInfo),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {
                  deleteItem(item);
                },
                icon: Icon(
                  Icons.shopping_cart,
                  color: Theme.of(context).textTheme.bodyMedium?.color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
