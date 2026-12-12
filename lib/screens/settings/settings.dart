import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/services/settings_service.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';

class Settings extends StatefulWidget {
  const Settings({super.key, required this.settings});

  final SettingsService settings;

  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  final _formKey = GlobalKey<FormState>();
  late final _urlController = TextEditingController(text: widget.settings.apiUrl);
  late final _keyController = TextEditingController(text: widget.settings.apiKey);
  bool _showKey = false;
  bool _saving = false;

  @override
  void dispose() {
    _urlController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.settings.setApiConnection(
        apiUrl: _urlController.text,
        apiKey: _keyController.text,
      );
      _urlController.text = widget.settings.apiUrl;
      messenger.showSnackBar(
        const SnackBar(content: Text('Einstellungen gespeichert')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Speichern fehlgeschlagen: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const StyledTitle('Einstellungen'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const StyledHeading('Darstellung'),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: widget.settings,
            builder: (context, _) => SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto),
                  label: Text('System'),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode),
                  label: Text('Hell'),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode),
                  label: Text('Dunkel'),
                ),
              ],
              selected: {widget.settings.themeMode},
              onSelectionChanged: (selection) =>
                  widget.settings.setThemeMode(selection.first),
            ),
          ),
          const SizedBox(height: 32),
          const StyledHeading('Server'),
          const SizedBox(height: 12),
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'API-Adresse',
                    hintText: 'https://example.org',
                    helperText: 'Basisadresse ohne /api/v1/…',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) =>
                      SettingsService.validateApiUrl(value ?? ''),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _keyController,
                  obscureText: !_showKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'API-Key',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _showKey ? 'Key verbergen' : 'Key anzeigen',
                      icon: Icon(
                          _showKey ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _showKey = !_showKey),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save),
                  label: const Text('Speichern'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
