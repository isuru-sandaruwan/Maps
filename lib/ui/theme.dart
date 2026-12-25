import 'package:material_ui/material_ui.dart';

import '../color_theme.dart';

const accentBlue = Color(0xFF1F6BFF);
const accentGreen = Color(0xFF1FA85A);
const pinRed = Color(0xFFF5325B);

ThemeData buildTheme(
  Brightness brightness, [
  ColorTheme theme = ColorTheme.blue,
]) {
  final dark = brightness == Brightness.dark;
  final panels = theme.panels(night: dark);
  final accent = Color(panels.accent);
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: accent,
        onPrimary: Colors.white,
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
    splashFactory: InkSparkle.splashFactory,
    dividerColor: scheme.onSurface.withValues(alpha: 0.08),
  );
}
