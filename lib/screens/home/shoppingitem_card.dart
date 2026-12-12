import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';

class ShoppingitemCard extends StatelessWidget {
  const ShoppingitemCard(this.item, this.deleteItem, this.editItem, {super.key});

  final ShoppingItem item;
  final Function(ShoppingItem) deleteItem;
  final Function(ShoppingItem) editItem;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: (){editItem(item);},
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20),
          child: Row(
            children: [
              StyledText(item.name),
              const Expanded(child: SizedBox()),
              IconButton(
                onPressed: (){deleteItem(item);}, 
                icon: Icon(Icons.shopping_cart,
                    color: Theme.of(context).textTheme.bodyMedium?.color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}