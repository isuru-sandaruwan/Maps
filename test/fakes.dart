import 'dart:convert';
import 'dart:io';

import 'package:geolocator/geolocator.dart';
import 'package:maps/models/trip_route.dart';
import 'package:maps/services/navigation_session.dart';
import 'package:maps/services/route_service.dart';

/// Colombo Fort to Cinnamon Gardens, with two alternatives. The roads, times,
/// lanes and speed limits are real. The traffic, toll gate and rest area
/// are made up, and the text was
/// rewritten into Mapbox's format, because no Mapbox key is used here.
List<String> get routeTexts => [
  for (final route in jsonDecode(
    File('test/data/colombo_routes.json').readAsStringSync(),
  ) as List)
    jsonEncode(route),
];

List<TripRoute> colomboRoutes() => [
  for (final text in routeTexts)
    TripRoute.fromMapbox(jsonDecode(text) as Map<String, dynamic>),
];

class FakeRoutes implements RouteService {
  FakeRoutes([this.answer]);

  /// What to answer instead of [colomboRoutes].
  List<TripRoute> Function()? answer;
  final asked = <({TravelMode mode, bool alternatives, double? heading})>[];

  @override
  Future<List<TripRoute>> routes(
    GeoPoint from,
    GeoPoint to, {
    TravelMode mode = TravelMode.driving,
    bool avoidTolls = false,
    bool avoidHighways = false,
    bool alternatives = true,
    double? heading,
  }) async {
    asked.add((mode: mode, alternatives: alternatives, heading: heading));
    return (answer ?? colomboRoutes)();
  }
}

class FakeSpeaker implements Speaker {
  final said = <String>[];

  @override
  Future<void> speak(String text) async => said.add(text);

  @override
  Future<void> stop() async {}
}

class FakeLocation extends GeolocatorPlatform {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      const Stream.empty();

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async => Position(
    latitude: 6.9337,
    longitude: 79.85,
    timestamp: DateTime(2026),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}
