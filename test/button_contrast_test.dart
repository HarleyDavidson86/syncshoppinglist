import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncshoppinglist/shared/input_dialog.dart';
import 'package:syncshoppinglist/shared/styled_text.dart';
import 'package:syncshoppinglist/theme.dart';

/// WCAG contrast ratio between a button's label and its background.
double _contrast(WidgetTester tester, Type button, String label) {
  final text = tester
      .widget<RichText>(
        find.descendant(of: find.text(label), matching: find.byType(RichText)),
      )
      .text
      .style!
      .color!;
  final background = tester
      .widget<Material>(
        find
            .descendant(of: find.byType(button), matching: find.byType(Material))
            .first,
      )
      .color!;
  final a = text.computeLuminance();
  final b = background.computeLuminance();
  return (max(a, b) + 0.05) / (min(a, b) + 0.05);
}

void main() {
  for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
    testWidgets('filled buttons are readable in the $name theme', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: const InputDialog(title: 'Neuer Eintrag'),
            floatingActionButton: FloatingActionButton(
              onPressed: () {},
              child: const StyledButtonText('+'),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Milch');
      await tester.pumpAndSettle();

      expect(_contrast(tester, FilledButton, 'OK'), greaterThan(4.5));
      expect(_contrast(tester, FloatingActionButton, '+'), greaterThan(4.5));
    });
  }
}
