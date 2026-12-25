import 'map_style.dart';

/// The colours of the app's panels and buttons, by day or by night.
typedef PanelColors = ({int accent, int surface, int container});

/// Colour themes the person can choose. Each has a day and a night look for
/// the panels and for the map. The colours of traffic, the arrow and the turn
/// card stay the same in all of them, because a driver reads those by colour.
enum ColorTheme {
  blue(
    'Blue',
    day: (accent: 0xFF1F6BFF, surface: 0xFFDCE2E9, container: 0xFFEBEFF4),
    night: (accent: 0xFF5B95FF, surface: 0xFF1B1D21, container: 0xFF2A2D33),
  ),
  green(
    'Green',
    day: (accent: 0xFF157F4E, surface: 0xFFDBE5DC, container: 0xFFEAF1EB),
    night: (accent: 0xFF2F9A66, surface: 0xFF181E1B, container: 0xFF262F2A),
  ),
  sunset(
    'Sunset',
    day: (accent: 0xFFC94F14, surface: 0xFFEAE0D5, container: 0xFFF4EDE5),
    night: (accent: 0xFFE0713A, surface: 0xFF211C18, container: 0xFF322A25),
  ),
  violet(
    'Violet',
    day: (accent: 0xFF6F45DB, surface: 0xFFE1DDEC, container: 0xFFEFECF6),
    night: (accent: 0xFF9272EC, surface: 0xFF1D1A25, container: 0xFF2D2938),
  ),
  rose(
    'Rose',
    day: (accent: 0xFFC92C64, surface: 0xFFEBDDE1, container: 0xFFF5ECEE),
    night: (accent: 0xFFE05A89, surface: 0xFF211A1D, container: 0xFF32282C),
  ),
  ocean(
    'Ocean',
    day: (accent: 0xFF0B7A86, surface: 0xFFD8E4E7, container: 0xFFE8F0F2),
    night: (accent: 0xFF2496A3, surface: 0xFF141F23, container: 0xFF213036),
  ),
  nord(
    'Nord',
    day: (accent: 0xFF4C6E9C, surface: 0xFFDEE3EB, container: 0xFFECEFF4),
    night: (accent: 0xFF6C8EBB, surface: 0xFF2A303C, container: 0xFF343B49),
  ),

  /// Real black at night, which saves power on OLED screens.
  black(
    'Black',
    day: (accent: 0xFF2B2D31, surface: 0xFFE1E2E4, container: 0xFFF0F0F1),
    night: (accent: 0xFF7A808A, surface: 0xFF000000, container: 0xFF1C1C1E),
  );

  const ColorTheme(this.label, {required this.day, required this.night});

  final String label;
  final PanelColors day, night;

  PanelColors panels({required bool night}) => night ? this.night : day;

  MapPalette map({required bool night}) =>
      night ? _nightMaps[this]! : _dayMaps[this]!;
}

final _dayMaps = {
  ColorTheme.blue: MapPalette.day,
  ColorTheme.green: MapPalette.day.copyWith(
    land: '#dbe3d9',
    built: '#d3dcd1',
    green: '#a9d39f',
    water: '#8ccad0',
    building: '#c3cec1',
    road: '#f3f7f2',
    roadCasing: '#aebcac',
  ),
  ColorTheme.sunset: MapPalette.day.copyWith(
    land: '#e9e0d3',
    built: '#e2d7c8',
    green: '#c5d6a4',
    water: '#96c4d8',
    building: '#d6c8b6',
    road: '#faf5ee',
    roadCasing: '#c6b59f',
    mainRoad: '#f9c87c',
    mainRoadCasing: '#d6973c',
  ),
  ColorTheme.violet: MapPalette.day.copyWith(
    land: '#dfdcea',
    built: '#d7d3e4',
    green: '#bcd8bf',
    water: '#a0b9ee',
    building: '#c9c4da',
    road: '#f5f3fa',
    roadCasing: '#b7b0cb',
  ),
  ColorTheme.rose: MapPalette.day.copyWith(
    land: '#eaddde',
    built: '#e3d3d5',
    green: '#c4d9b6',
    water: '#a3c5e6',
    building: '#d8c4c8',
    road: '#fbf4f5',
    roadCasing: '#c8afb4',
  ),
  ColorTheme.ocean: MapPalette.day.copyWith(
    land: '#d7e2e5',
    built: '#cedbdf',
    green: '#b0d6bd',
    water: '#79bccf',
    building: '#bccdd3',
    road: '#f2f7f8',
    roadCasing: '#a7bbc2',
  ),
  ColorTheme.nord: MapPalette.day.copyWith(
    land: '#dfe4ec',
    built: '#d6dce6',
    green: '#c3d3b8',
    water: '#9bbcd3',
    building: '#c6cedb',
    road: '#f5f7fa',
    roadCasing: '#adb7c7',
    mainRoad: '#f0d5a0',
    mainRoadCasing: '#c9a566',
  ),
  ColorTheme.black: MapPalette.day.copyWith(
    land: '#dfe0e2',
    built: '#d6d7da',
    green: '#c6d0c4',
    water: '#aebac7',
    building: '#c6c8cc',
    road: '#f8f8f9',
    roadCasing: '#b2b5ba',
    mainRoad: '#ffffff',
    mainRoadCasing: '#83888f',
    waterText: '#4b5e73',
  ),
};

final _nightMaps = {
  ColorTheme.blue: MapPalette.night,
  ColorTheme.green: MapPalette.night.copyWith(
    land: '#18201c',
    built: '#1c2621',
    green: '#1d3a29',
    water: '#10313a',
    building: '#26322b',
    road: '#37463d',
  ),
  ColorTheme.sunset: MapPalette.night.copyWith(
    land: '#231d18',
    built: '#2a231d',
    green: '#2b3320',
    water: '#142d3d',
    building: '#362d25',
    road: '#4a3f35',
    mainRoad: '#74562f',
    rail: '#4d4238',
  ),
  ColorTheme.violet: MapPalette.night.copyWith(
    land: '#1e1b28',
    built: '#242031',
    green: '#20312d',
    water: '#1a2750',
    building: '#302b40',
    road: '#423c57',
    rail: '#443e58',
  ),
  ColorTheme.rose: MapPalette.night.copyWith(
    land: '#241b1f',
    built: '#2b2025',
    green: '#28322a',
    water: '#172a45',
    building: '#38292f',
    road: '#4c3a41',
    rail: '#4e3d44',
  ),
  ColorTheme.ocean: MapPalette.night.copyWith(
    land: '#152126',
    built: '#19282e',
    green: '#17342e',
    water: '#0b3344',
    building: '#22343b',
    road: '#324850',
    rail: '#33484f',
  ),
  ColorTheme.nord: MapPalette.night.copyWith(
    land: '#2e3440',
    built: '#333a47',
    green: '#38483f',
    water: '#23405a',
    building: '#3d4555',
    road: '#525d72',
    roadCasing: '#242933',
    mainRoad: '#7a6a49',
    mainRoadCasing: '#2a2a2b',
    rail: '#565f72',
    waterText: '#88b0cc',
  ),
  ColorTheme.black: MapPalette.night.copyWith(
    land: '#000000',
    built: '#070708',
    green: '#0c1a10',
    water: '#0a1622',
    building: '#17181a',
    road: '#2f3135',
    roadCasing: '#000000',
    mainRoad: '#54503f',
    mainRoadCasing: '#0a0a0a',
    rail: '#2f3237',
  ),
};
