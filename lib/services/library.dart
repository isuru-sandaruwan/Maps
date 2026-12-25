import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../color_theme.dart';
import '../models/place.dart';
import '../models/trip_route.dart';
import '../trip_view.dart';
import '../vehicle_icon.dart';

/// What the person keeps on this phone: saved places, Home, Work, recent
/// places and map settings. Nothing here leaves the phone.
class Library extends ChangeNotifier {
  Library(this._prefs) {
    _saved = _readList('saved');
    _recent = _readList('recent');
    _home = _readList('home').firstOrNull;
    _work = _readList('work').firstOrNull;
  }

  final SharedPreferences _prefs;
  static const _maxRecent = 20;

  late List<Place> _saved;
  late List<Place> _recent;
  Place? _home;
  Place? _work;

  List<Place> get saved => List.unmodifiable(_saved);
  List<Place> get recent => List.unmodifiable(_recent);
  Place? get home => _home;
  Place? get work => _work;

  bool isSaved(Place place) => _saved.any((p) => p.id == place.id);

  void toggleSaved(Place place) {
    if (isSaved(place)) {
      _saved.removeWhere((p) => p.id == place.id);
    } else {
      _saved.insert(0, place);
    }
    _write('saved', _saved);
  }

  void addRecent(Place place) {
    _recent
      ..removeWhere((p) => p.id == place.id)
      ..insert(0, place);
    if (_recent.length > _maxRecent) _recent.length = _maxRecent;
    _write('recent', _recent);
  }

  void clearRecent() {
    _recent.clear();
    _write('recent', _recent);
  }

  void setHome(Place? place) {
    _home = place;
    _write('home', [?place]);
  }

  void setWork(Place? place) {
    _work = place;
    _write('work', [?place]);
  }

  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_prefs.getString('theme')] ??
      ThemeMode.system;
  set themeMode(ThemeMode mode) {
    _prefs.setString('theme', mode.name);
    notifyListeners();
  }

  TripView get tripView =>
      TripView.values.asNameMap()[_prefs.getString('tripView')] ??
      TripView.tilted;
  set tripView(TripView view) {
    _prefs.setString('tripView', view.name);
    notifyListeners();
  }

  /// What stands for the person during a trip, kept for each way to travel.
  /// Until they choose, it is the arrow, or in the detailed view a model.
  VehicleIcon vehicleIcon(TravelMode mode) =>
      VehicleIcon.values.asNameMap()[_prefs.getString('icon-${mode.name}')] ??
      (tripView == TripView.detailed
          ? VehicleIcon.usualFor(mode)
          : VehicleIcon.arrow);
  VehicleColor vehicleColor(TravelMode mode) =>
      VehicleColor.values.asNameMap()[_prefs.getString(
        'icon-color-${mode.name}',
      )] ??
      VehicleColor.white;
  void setVehicle(TravelMode mode, VehicleIcon icon, VehicleColor color) {
    _prefs.setString('icon-${mode.name}', icon.name);
    _prefs.setString('icon-color-${mode.name}', color.name);
    notifyListeners();
  }

  ColorTheme get colorTheme =>
      ColorTheme.values.asNameMap()[_prefs.getString('colorTheme')] ??
      ColorTheme.classic;
  set colorTheme(ColorTheme theme) {
    _prefs.setString('colorTheme', theme.name);
    notifyListeners();
  }

  /// The person's own Mapbox key, or empty.
  String get mapboxKey => _prefs.getString('mapboxKey') ?? '';
  set mapboxKey(String key) {
    _prefs.setString('mapboxKey', key);
    notifyListeners();
  }

  /// Satellite images in place of the drawn map.
  bool get satellite => _prefs.getBool('satellite') ?? false;
  set satellite(bool on) {
    _prefs.setBool('satellite', on);
    notifyListeners();
  }

  /// By day, a map in the colours of nature instead of those of the theme.
  bool get naturalColors => _prefs.getBool('naturalColors') ?? true;
  set naturalColors(bool on) {
    _prefs.setBool('naturalColors', on);
    notifyListeners();
  }

  bool get showTraffic => _prefs.getBool('showTraffic') ?? true;
  set showTraffic(bool on) {
    _prefs.setBool('showTraffic', on);
    notifyListeners();
  }

  bool get buildings3d => _prefs.getBool('buildings3d') ?? true;
  set buildings3d(bool on) {
    _prefs.setBool('buildings3d', on);
    notifyListeners();
  }

  bool get showPlaces => _prefs.getBool('showPlaces') ?? true;
  set showPlaces(bool on) {
    _prefs.setBool('showPlaces', on);
    notifyListeners();
  }

  List<Place> _readList(String key) {
    try {
      final list = jsonDecode(_prefs.getString(key) ?? '[]') as List;
      return [for (final p in list) Place.fromJson(p as Map<String, dynamic>)];
    } on Object {
      return []; // Unreadable data must not stop the app from opening.
    }
  }

  void _write(String key, List<Place> places) {
    _prefs.setString(key, jsonEncode(places));
    notifyListeners();
  }
}
