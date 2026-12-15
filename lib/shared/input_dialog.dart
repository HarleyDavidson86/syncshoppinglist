import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';

/// A dialog that asks for a single line of text.
///
/// Based on https://medium.com/@alexey.inkin/announcing-input-dialog-package-for-flutter-df590924e884
class InputDialog extends StatefulWidget {
  const InputDialog({
    super.key,
    required this.title,
    this.initialValue = '',
    this.cancelText = 'Abbruch',
    this.okText = 'OK',
  });

  /// The dialog title.
  final String title;

  /// The text the field starts with.
  final String initialValue;

  /// The label of the button that closes the dialog without a result.
  final String cancelText;

  /// The label of the button that closes the dialog and returns the text.
  final String okText;

  /// Shows the dialog and returns the trimmed input, or `null` on cancel.
  ///
  /// The result is never empty: OK stays disabled while the field is blank.
  static Future<String?> show({
    required BuildContext context,
    required String title,
    String initialValue = '',
    String cancelText = 'Abbruch',
    String okText = 'OK',
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => InputDialog(
        title: title,
        initialValue: initialValue,
        cancelText: cancelText,
        okText: okText,
      ),
    );
  }

  @override
  State<InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<InputDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initialValue.length,
        );

  String get _value => _controller.text.trim();

  void _submit() {
    if (_value.isNotEmpty) {
      Navigator.pop(context, _value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: StyledTitle(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: StyledButtonText(widget.cancelText),
        ),
        ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => FilledButton(
            onPressed: _value.isEmpty ? null : _submit,
            child: StyledButtonText(widget.okText),
          ),
        ),
      ],
    );
  }
}
