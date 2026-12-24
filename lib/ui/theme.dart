import 'package:material_ui/material_ui.dart';

const accentBlue = Color(0xFF1F6BFF);
const accentGreen = Color(0xFF1FA85A);
const pinRed = Color(0xFFF5325B);

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: accentBlue,
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFF5B95FF) : accentBlue,
        onPrimary: Colors.white,
        surface: dark ? const Color(0xFF1B1D21) : const Color(0xFFDCE2E9),
        // Search field, chips and cards on a panel.
        surfaceContainer: dark
            ? const Color(0xFF2A2D33)
            : const Color(0xFFEBEFF4),
        onSurface: dark ? const Color(0xFFECEEF2) : const Color(0xFF191B1F),
        onSurfaceVariant: dark
            ? const Color(0xFFA2A8B3)
            : const Color(0xFF535B68),
      );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkSparkle.splashFactory,
    dividerColor: scheme.onSurface.withValues(alpha: 0.08),
  );
}
