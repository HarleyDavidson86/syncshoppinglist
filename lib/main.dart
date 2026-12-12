import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/screens/home/home.dart';
import 'package:syncshoppinglist/services/settings_service.dart';
import 'package:syncshoppinglist/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = SettingsService();
  await settings.load();
  runApp(App(settings: settings));
}

class App extends StatelessWidget {
  const App({super.key, required this.settings});

  final SettingsService settings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        theme: lightTheme,
        darkTheme: darkTheme,
        themeMode: settings.themeMode,
        home: Home(settings: settings),
      ),
    );
  }
}
