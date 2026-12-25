import 'package:material_ui/material_ui.dart';

import '../color_theme.dart';

const accentBlue = Color(0xFF1F6BFF);
const accentGreen = Color(0xFF1FA85A);
const pinRed = Color(0xFFF5325B);

/// White or nearly black, whichever suits text on [background]. White is kept
/// for as long as it is easy to read.
Color inkOn(Color background) =>
    1.05 / (background.computeLuminance() + 0.05) >= 3.2
    ? Colors.white
    : const Color(0xFF17191E);

ThemeData buildTheme(
  Brightness brightness, [
  ColorTheme theme = ColorTheme.classic,
]) {
  final dark = brightness == Brightness.dark;
  final panels = theme.panels(night: dark);
  final accent = Color(panels.accent);
  final button = Color(panels.button), highlight = Color(panels.highlight);
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: accent,
        onPrimary: inkOn(accent),
        primaryContainer: button,
        onPrimaryContainer: inkOn(button),
        secondaryContainer: highlight,
        onSecondaryContainer: inkOn(highlight),
        // The card with the next turn.
        inverseSurface: Color(panels.card),
        surface: Color(panels.surface),
        // Search field, chips and cards on a panel.
        surfaceContainer: Color(panels.container),
        onSurface: dark ? const Color(0xFFECEEF2) : const Color(0xFF191B1F),
        onSurfaceVariant: dark
            ? const Color(0xFFA2A8B3)
            : const Color(0xFF535B68),
      );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: scheme.surface),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
      ),
    ),
    splashFactory: InkSparkle.splashFactory,
    dividerColor: scheme.onSurface.withValues(alpha: 0.08),
  );
}
