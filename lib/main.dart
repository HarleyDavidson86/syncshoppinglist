import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/screens/home/home.dart';
import 'package:syncshoppinglist/services/api_client.dart';
import 'package:syncshoppinglist/services/auto_sync.dart';
import 'package:syncshoppinglist/services/item_service.dart';
import 'package:syncshoppinglist/services/settings_service.dart';
import 'package:syncshoppinglist/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = SettingsService();
  final items = ShoppingitemService(
    createApi: () => settings.isApiConfigured
        ? ApiClient(baseUrl: settings.apiUrl, apiKey: settings.apiKey)
        : null,
  );
  await Future.wait([settings.load(), items.load()]);
  AutoSync(items: items, settings: settings).start();
  runApp(App(settings: settings, items: items));
}

class App extends StatelessWidget {
  const App({super.key, required this.settings, required this.items});

  final SettingsService settings;
  final ShoppingitemService items;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        theme: lightTheme,
        darkTheme: darkTheme,
        themeMode: settings.themeMode,
        home: Home(settings: settings, items: items),
      ),
    );
  }
}
