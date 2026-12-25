import 'package:flutter_test/flutter_test.dart';
import 'package:maps/color_theme.dart';
import 'package:maps/map_style.dart';
import 'package:maps/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

Color _hex(String hex) =>
    Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

void main() {
  for (final theme in ColorTheme.values) {
    for (final night in [false, true]) {
      test('${theme.label} is readable by ${night ? 'night' : 'day'}', () {
        final colors = buildTheme(
          night ? Brightness.dark : Brightness.light,
          theme,
        ).colorScheme;
        for (final panel in [colors.surface, colors.surfaceContainer]) {
          expect(_contrast(colors.onSurface, panel), greaterThan(7));
          expect(_contrast(colors.onSurfaceVariant, panel), greaterThan(4.5));
          expect(_contrast(colors.primary, panel), greaterThan(3));
        }
        for (final (ink, fill) in [
          (colors.onPrimaryContainer, colors.primaryContainer),
          (colors.onSecondaryContainer, colors.secondaryContainer),
          (colors.onPrimary, colors.primary),
        ]) {
          expect(_contrast(ink, fill), greaterThan(3.1));
        }
        // The next turn is read at a glance.
        expect(_contrast(Colors.white, colors.inverseSurface), greaterThan(7));

        final map = theme.map(night: night);
        expect(_contrast(_hex(map.text), _hex(map.land)), greaterThan(7));
        expect(_contrast(_hex(map.minorText), _hex(map.land)), greaterThan(4));
        expect(_contrast(_hex(map.road), _hex(map.land)), greaterThan(1.15));
        expect(buildMapStyle(night: night, palette: map), contains(map.land));
      });
    }
  }
}
