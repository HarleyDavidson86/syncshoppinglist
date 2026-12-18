import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:syncshoppinglist/main.dart';
import 'package:syncshoppinglist/screens/home/shoppingitem_card.dart';
import 'package:syncshoppinglist/services/api_client.dart';
import 'package:syncshoppinglist/services/item_service.dart';
import 'package:syncshoppinglist/services/settings_service.dart';

void main() {
  testWidgets('offline: adding warns, cloud shows the count, pull reports', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    FlutterSecureStorage.setMockInitialValues({});
    final settings = SettingsService();
    await settings.setApiConnection(apiUrl: 'https://example.org', apiKey: 'k');
    final items = ShoppingitemService(
      createApi: () => ApiClient(
        baseUrl: settings.apiUrl,
        apiKey: settings.apiKey,
        client: MockClient((_) async => throw http.ClientException('offline')),
      ),
    );
    await tester.pumpWidget(App(settings: settings, items: items));
    expect(find.byIcon(Icons.cloud_upload), findsNothing);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Milch');
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Milch'), findsOneWidget);
    expect(
      find.text('Keine Verbindung – wird später synchronisiert'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.cloud_upload), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await tester.fling(find.text('Milch'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(
      find.text('Keine Verbindung – Liste nicht aktualisiert'),
      findsOneWidget,
    );
  });

  testWidgets('ticking off fades the item out before it is removed', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    FlutterSecureStorage.setMockInitialValues({});
    final settings = SettingsService();
    final items = ShoppingitemService(createApi: () => null);
    await items.addItem('Milch');
    await tester.pumpWidget(App(settings: settings, items: items));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.shopping_cart));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Milch'), findsOneWidget);
    expect(items.items, hasLength(1));

    await tester.pumpAndSettle();
    expect(find.text('Milch'), findsNothing);
    expect(items.items, isEmpty);
  });

  testWidgets('newest item is on top, adding does not cancel a fade-out', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    FlutterSecureStorage.setMockInitialValues({});
    final settings = SettingsService();
    final items = ShoppingitemService(createApi: () => null);
    await items.addItem('Milch');
    await items.addItem('Brot');
    await tester.pumpWidget(App(settings: settings, items: items));
    await tester.pumpAndSettle();

    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('Brot'), lessThan(top('Milch')));

    await tester.tap(find.byIcon(Icons.shopping_cart).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await items.addItem('Eier');
    await tester.pumpAndSettle();

    expect(find.text('Brot'), findsNothing);
    expect(items.items.map((item) => item.name), ['Milch', 'Eier']);
    expect(top('Eier'), lessThan(top('Milch')));
  });

  testWidgets('a new item grows in on top, also when scrolled down', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    FlutterSecureStorage.setMockInitialValues({});
    final settings = SettingsService();
    final items = ShoppingitemService(createApi: () => null);
    for (var i = 0; i < 30; i++) {
      await items.addItem('Eintrag $i');
    }
    await tester.pumpWidget(App(settings: settings, items: items));

    double height(String name) => tester
        .getSize(
          find.ancestor(
            of: find.text(name),
            matching: find.byType(ShoppingitemCard),
          ),
        )
        .height;
    // Items loaded at the start are there at once.
    final full = height('Eintrag 29');
    expect(full, greaterThan(50));

    // While the list is at the top, the card grows step by step.
    await items.addItem('Milch');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(height('Milch'), inExclusiveRange(0, full));
    expect(height('Eintrag 29'), full);
    await tester.pumpAndSettle();
    expect(height('Milch'), full);

    // Scrolling items into view does not animate them.
    await tester.drag(find.byType(ListView), const Offset(0, -1200));
    await tester.pump();
    expect(find.text('Milch'), findsNothing);
    expect(height('Eintrag 12'), full);

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Brot');
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(height('Brot'), full);
    expect(
      tester.getTopLeft(find.text('Brot')).dy,
      lessThan(tester.getTopLeft(find.text('Milch')).dy),
    );
  });
}
