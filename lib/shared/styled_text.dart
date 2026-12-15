import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

class StyledText extends StatelessWidget {
  const StyledText(this.text, {super.key, this.fontWeight});

  final String text;

  /// Overrides the weight of the theme's body text, e.g. to emphasize it.
  final FontWeight? fontWeight;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.kanit(
        textStyle: Theme.of(context).textTheme.bodyMedium,
        fontWeight: fontWeight,
      ),
    );
  }
}

/// The label of a button. Unlike [StyledText] it keeps the text color the
/// button sets for its background and its enabled or disabled state.
class StyledButtonText extends StatelessWidget {
  const StyledButtonText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: GoogleFonts.kanit(
        textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: DefaultTextStyle.of(context).style.color,
        ),
      ),
    );
  }
}

class StyledHeading extends StatelessWidget {
  const StyledHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: GoogleFonts.kanit(
        textStyle: Theme.of(context).textTheme.headlineMedium,
      ),
    );
  }
}

class StyledTitle extends StatelessWidget {
  const StyledTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: GoogleFonts.kanit(
        textStyle: Theme.of(context).textTheme.titleMedium,
      ),
    );
  }
}

/// Small, muted text for secondary details such as ids or dates.
class StyledCaption extends StatelessWidget {
  const StyledCaption(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyMedium;
    return Text(
      text,
      style: GoogleFonts.kanit(
        textStyle: base?.copyWith(
          fontSize: 11,
          letterSpacing: 0.5,
          color: base.color?.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}
