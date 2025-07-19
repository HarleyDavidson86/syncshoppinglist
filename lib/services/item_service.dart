import 'package:syncshoppinglist/entities/shopping_item.dart';

class ShoppingitemService {
  final List<ShoppingItem> _items = <ShoppingItem>[];

  void addItem(String newItemName) {
    for (var shoppingItem in _items) {
      if (shoppingItem.name == newItemName) {
        //Item already in list.
        return;
      }
    }
    //TODO Send to backend
    ShoppingItem newItem = ShoppingItem();
    newItem.name = newItemName;
    _items.add(newItem);
  }

  ShoppingItem getItemAtIndex(int index) {
    return _items.elementAt(index);
  }

  void updateItem(ShoppingItem item) {
    //var indexOfItem = _items.indexOf(oldName);
    //if (indexOfItem != -1) {
    //  _items.removeAt(indexOfItem);
    //  _items.insert(indexOfItem, newName);
    //}
  }

  void deleteItem(ShoppingItem item) {
    //_items.remove(name);
    _items.remove(item);
  }

  int get itemCount => _items.length; 
}
