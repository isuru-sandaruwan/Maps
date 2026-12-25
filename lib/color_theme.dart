import 'map_style.dart';

/// The colours of the app's panels and buttons, by day or by night.
///
/// `accent` is for text and icons on the panels, so it is dark by day and
/// light by night. `button` fills the main buttons and `highlight` marks what
/// is chosen. `card` is behind the white text of the next turn.
typedef PanelColors = ({
  int accent,
  int button,
  int highlight,
  int surface,
  int container,
  int card,
});

/// Colour themes the person can choose. All but [classic] come from palettes
/// of four colours, which are in [swatch]. Where one of the
/// four is too pale or too bright to read, a darker or lighter tone of it is
/// used instead.
///
/// The colours of traffic, the arrow, stops and speed limits stay the same in
/// all themes, because a driver reads those by colour.
enum ColorTheme {
  classic(
    'Classic',
    swatch: [0xFF1F6BFF, 0xFFDCE2E9, 0xFF93C3E8, 0xFF1B1C20],
    day: (
      accent: 0xFF1F6BFF,
      button: 0xFF1F6BFF,
      highlight: 0xFFC1D0ED,
      surface: 0xFFDCE2E9,
      container: 0xFFEBEFF4,
      card: 0xFF1B1C20,
    ),
    night: (
      accent: 0xFF5B95FF,
      button: 0xFF3D7DF5,
      highlight: 0xFF2B3A56,
      surface: 0xFF1B1D21,
      container: 0xFF2A2D33,
      card: 0xFF1B1C20,
    ),
  ),
  sunset(
    'Sunset',
    swatch: [0xFFF9ED69, 0xFFF08A5D, 0xFFB83B5E, 0xFF6A2C70],
    day: (
      accent: 0xFFB83B5E,
      button: 0xFFB83B5E,
      highlight: 0xFFF08A5D,
      surface: 0xFFF6DFC8,
      container: 0xFFFCEFDC,
      card: 0xFF6A2C70,
    ),
    night: (
      accent: 0xFFF08A5D,
      button: 0xFFB83B5E,
      highlight: 0xFFF9ED69,
      surface: 0xFF2B1530,
      container: 0xFF412148,
      card: 0xFF6A2C70,
    ),
  ),
  midnight(
    'Midnight',
    swatch: [0xFF222831, 0xFF393E46, 0xFF00ADB5, 0xFFEEEEEE],
    day: (
      accent: 0xFF00747A,
      button: 0xFF222831,
      highlight: 0xFF00ADB5,
      surface: 0xFFDDE1E4,
      container: 0xFFEEEEEE,
      card: 0xFF222831,
    ),
    night: (
      accent: 0xFF12BDC5,
      button: 0xFF00ADB5,
      highlight: 0xFF00ADB5,
      surface: 0xFF222831,
      container: 0xFF393E46,
      card: 0xFF393E46,
    ),
  ),
  candy(
    'Candy',
    swatch: [0xFFF38181, 0xFFFCE38A, 0xFFEAFFD0, 0xFF95E1D3],
    day: (
      accent: 0xFFB23A40,
      button: 0xFFF38181,
      highlight: 0xFF95E1D3,
      surface: 0xFFDFF2C6,
      container: 0xFFEFFCDD,
      card: 0xFF2A5D54,
    ),
    night: (
      accent: 0xFFF38181,
      button: 0xFFF38181,
      highlight: 0xFFFCE38A,
      surface: 0xFF1C2B28,
      container: 0xFF2A3D39,
      card: 0xFF2A5D54,
    ),
  ),
  neon(
    'Neon',
    swatch: [0xFF08D9D6, 0xFF252A34, 0xFFFF2E63, 0xFFEAEAEA],
    day: (
      accent: 0xFFC9103F,
      button: 0xFFFF2E63,
      highlight: 0xFF08D9D6,
      surface: 0xFFDDDFE2,
      container: 0xFFEAEAEA,
      card: 0xFF252A34,
    ),
    night: (
      accent: 0xFF08D9D6,
      button: 0xFFFF2E63,
      highlight: 0xFF08D9D6,
      surface: 0xFF252A34,
      container: 0xFF343B48,
      card: 0xFF343B48,
    ),
  ),
  marina(
    'Marina',
    swatch: [0xFF364F6B, 0xFF3FC1C9, 0xFFF5F5F5, 0xFFFC5185],
    day: (
      accent: 0xFF364F6B,
      button: 0xFFFC5185,
      highlight: 0xFF3FC1C9,
      surface: 0xFFD9E5EB,
      container: 0xFFF0F3F5,
      card: 0xFF364F6B,
    ),
    night: (
      accent: 0xFF3FC1C9,
      button: 0xFFFC5185,
      highlight: 0xFF3FC1C9,
      surface: 0xFF1C2A3A,
      container: 0xFF2A3E54,
      card: 0xFF364F6B,
    ),
  ),
  tropical(
    'Tropical',
    swatch: [0xFF00B8A9, 0xFFF8F3D4, 0xFFF6416C, 0xFFFFDE7D],
    day: (
      accent: 0xFF00766C,
      button: 0xFFF6416C,
      highlight: 0xFFFFDE7D,
      surface: 0xFFEFE7BF,
      container: 0xFFF8F3D4,
      card: 0xFF005C54,
    ),
    night: (
      accent: 0xFF1CCBBC,
      button: 0xFFF6416C,
      highlight: 0xFFFFDE7D,
      surface: 0xFF0F2B29,
      container: 0xFF18413D,
      card: 0xFF005C54,
    ),
  ),
  pastel(
    'Pastel',
    swatch: [0xFFA8D8EA, 0xFFAA96DA, 0xFFFCBAD3, 0xFFFFFFD2],
    day: (
      accent: 0xFF6448AE,
      button: 0xFFAA96DA,
      highlight: 0xFFFCBAD3,
      surface: 0xFFCFE6F0,
      container: 0xFFE8F3F8,
      card: 0xFF46397A,
    ),
    night: (
      accent: 0xFFBBA9EA,
      button: 0xFFAA96DA,
      highlight: 0xFFFCBAD3,
      surface: 0xFF211D33,
      container: 0xFF332D4C,
      card: 0xFF46397A,
    ),
  ),
  mint(
    'Mint',
    swatch: [0xFFE4F9F5, 0xFF30E3CA, 0xFF11999E, 0xFF40514E],
    day: (
      accent: 0xFF0B6D71,
      button: 0xFF11999E,
      highlight: 0xFF30E3CA,
      surface: 0xFFCFEBE5,
      container: 0xFFE4F9F5,
      card: 0xFF40514E,
    ),
    night: (
      accent: 0xFF30E3CA,
      button: 0xFF11999E,
      highlight: 0xFF30E3CA,
      surface: 0xFF1D2927,
      container: 0xFF2E3F3C,
      card: 0xFF40514E,
    ),
  );

  const ColorTheme(
    this.label, {
    required this.swatch,
    required this.day,
    required this.night,
  });

  final String label;

  /// Four colours that stand for the theme where it is chosen.
  final List<int> swatch;
  final PanelColors day, night;

  PanelColors panels({required bool night}) => night ? this.night : day;

  MapPalette map({required bool night}) =>
      (night ? _nightMaps[this] : _dayMaps[this]) ??
      (night ? MapPalette.night : MapPalette.day);
}

final _dayMaps = {
  ColorTheme.sunset: _day('#efe1cf', green: '#d0d9a2', water: '#9fc3da'),
  ColorTheme.midnight: _day('#dcdfe3', green: '#bfd6c4', water: '#8ccbd1'),
  ColorTheme.candy: _day('#dde8cc', green: '#b9dca2', water: '#90d3cf'),
  ColorTheme.neon: _day('#dfe1e4', green: '#c0d9c2', water: '#84d8dc'),
  ColorTheme.marina: _day('#dce4ea', green: '#bcd9c0', water: '#7fc9d4'),
  ColorTheme.tropical: _day('#ede6ca', green: '#c3da9a', water: '#80cdc9'),
  ColorTheme.pastel: _day('#e2dff0', green: '#c2dfc2', water: '#a3d3e8'),
  ColorTheme.mint: _day('#d8ebe6', green: '#aedcb0', water: '#76cbd0'),
};

final _nightMaps = {
  ColorTheme.sunset: _night('#26142b', green: '#2f3127', water: '#1c2756'),
  ColorTheme.midnight: _night('#1d222a', green: '#1f362e', water: '#0f3a45'),
  ColorTheme.candy: _night('#1a2523', green: '#26432e', water: '#14404c'),
  ColorTheme.neon: _night('#1f232c', green: '#20362d', water: '#0e3e4c'),
  ColorTheme.marina: _night('#1a2635', green: '#1f3c35', water: '#123f55'),
  ColorTheme.tropical: _night('#0f2523', green: '#1e4429', water: '#0c3f4e'),
  ColorTheme.pastel: _night('#1e1b2e', green: '#243830', water: '#23365f'),
  ColorTheme.mint: _night('#1b2524', green: '#20432f', water: '#10434a'),
};

/// A day map on [land], with roads lighter and buildings darker than it.
MapPalette _day(String land, {required String green, required String water}) =>
    MapPalette.day.copyWith(
      land: land,
      built: _mix(land, '#5a6472', 0.05),
      green: green,
      water: water,
      building: _mix(land, '#5a6472', 0.16),
      road: _mix(land, '#ffffff', 0.72),
      roadCasing: _mix(land, '#5a6472', 0.32),
    );

/// A night map on [land], with roads and buildings a little lighter.
MapPalette _night(
  String land, {
  required String green,
  required String water,
}) => MapPalette.night.copyWith(
  land: land,
  built: _mix(land, '#c5cede', 0.03),
  green: green,
  water: water,
  building: _mix(land, '#c5cede', 0.09),
  road: _mix(land, '#c5cede', 0.2),
  roadCasing: _mix(land, '#000000', 0.3),
  rail: _mix(land, '#c5cede', 0.2),
);

/// [share] of colour [b] in colour [a], both like "#1f6bff".
String _mix(String a, String b, double share) {
  final from = int.parse(a.substring(1), radix: 16);
  final to = int.parse(b.substring(1), radix: 16);
  var mixed = 0;
  for (final shift in [16, 8, 0]) {
    final x = from >> shift & 255, y = to >> shift & 255;
    mixed |= (x + (y - x) * share).round() << shift;
  }
  return '#${mixed.toRadixString(16).padLeft(6, '0')}';
}
