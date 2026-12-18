import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/entities/shopping_item.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';

/// Expands and fades in when created with [animateIn].
///
/// Fades out and collapses before it reports the delete, so the items below
/// slide up instead of jumping. Give it a key per item (`localId`), or the
/// animation state stays with the list position.
class ShoppingitemCard extends StatefulWidget {
  const ShoppingitemCard(
    this.item,
    this.deleteItem,
    this.editItem, {
    super.key,
    this.animateIn = false,
  });

  final ShoppingItem item;
  final Future<void> Function(ShoppingItem) deleteItem;
  final Function(ShoppingItem) editItem;
  final bool animateIn;

  @override
  State<ShoppingitemCard> createState() => _ShoppingitemCardState();
}

class _ShoppingitemCardState extends State<ShoppingitemCard>
    with SingleTickerProviderStateMixin {
  /// 1 = fully shown, 0 = gone.
  late final AnimationController _visibility = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: widget.animateIn ? 0 : 1,
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _visibility,
    curve: Curves.easeInOut,
  );

  bool _removing = false;

  ShoppingItem get item => widget.item;

  @override
  void initState() {
    super.initState();
    if (widget.animateIn) {
      _visibility.forward();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _visibility.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    setState(() => _removing = true);
    await _visibility.reverse();
    await widget.deleteItem(item);
    // Normally the item is gone and this card with it. A refused delete puts
    // the item back, so show the card again.
    if (mounted) {
      setState(() => _removing = false);
      _visibility.value = 1;
    }
  }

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
    return SizeTransition(
      sizeFactor: _curve,
      alignment: Alignment.topCenter,
      child: FadeTransition(opacity: _curve, child: _buildCard(context)),
    );
  }

  Widget _buildCard(BuildContext context) {
    return InkWell(
      onTap: _removing ? null : () => widget.editItem(item),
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
                onPressed: _removing ? null : _remove,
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
