import 'package:flutter_test/flutter_test.dart';
import 'package:maps/color_theme.dart';
import 'package:maps/models/place.dart';
import 'package:maps/models/trip_route.dart';
import 'package:maps/services/library.dart';
import 'package:maps/vehicle_icon.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

Place place(int n) => Place(
  name: 'Place $n',
  latitude: n / 10,
  longitude: 80,
  osmType: 'N',
  osmId: n,
);

void main() {
  test('keeps places and settings after a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Library(prefs)
      ..toggleSaved(place(1))
      ..toggleSaved(place(2))
      ..toggleSaved(place(1))
      ..setHome(place(3))
      ..themeMode = ThemeMode.dark
      ..colorTheme = ColorTheme.sunset
      ..satellite = true
      ..naturalColors = false
      ..setVehicle(TravelMode.driving, VehicleIcon.suv, VehicleColor.red);

    final reopened = Library(prefs);
    expect(reopened.saved.map((p) => p.name), ['Place 2']);
    expect(reopened.home?.name, 'Place 3');
    expect(reopened.work, isNull);
    expect(reopened.themeMode, ThemeMode.dark);
    expect(reopened.colorTheme, ColorTheme.sunset);
    expect(reopened.satellite, isTrue);
    expect(reopened.naturalColors, isFalse);
    expect(reopened.vehicleIcon(TravelMode.driving), VehicleIcon.suv);
    expect(reopened.vehicleColor(TravelMode.driving), VehicleColor.red);
    expect(reopened.vehicleColor(TravelMode.walking), VehicleColor.white);
  });

  test('recent places are newest first, once each, and limited', () async {
    SharedPreferences.setMockInitialValues({});
    final library = Library(await SharedPreferences.getInstance());
    for (var n = 0; n < 30; n++) {
      library.addRecent(place(n));
    }
    library.addRecent(place(20));
    expect(library.recent, hasLength(20));
    expect(library.recent.first.name, 'Place 20');
    expect(library.recent.where((p) => p.name == 'Place 20'), hasLength(1));
  });

  test('damaged stored data does not stop the app', () async {
    SharedPreferences.setMockInitialValues({'saved': '{oops'});
    expect(Library(await SharedPreferences.getInstance()).saved, isEmpty);
  });
}
