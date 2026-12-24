import 'dart:convert';
import 'dart:io';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maps/models/trip_route.dart';
import 'package:maps/services/navigation_session.dart';

/// A real answer of the route server: Colombo Fort to Cinnamon Gardens, with
/// two alternatives.
String get routeJson => File('test/data/colombo_route.json').readAsStringSync();

List<TripRoute> colomboRoutes() {
  final json = jsonDecode(routeJson) as Map<String, dynamic>;
  return [
    TripRoute.fromValhalla(json['trip'] as Map<String, dynamic>),
    for (final other in json['alternates'] as List)
      TripRoute.fromValhalla(
        (other as Map<String, dynamic>)['trip'] as Map<String, dynamic>,
      ),
  ];
}

MockClient routeServer({List<Map<String, dynamic>>? asked}) =>
    MockClient((request) async {
      final limits = request.url.path.endsWith('trace_attributes');
      if (!limits) {
        asked?.add(jsonDecode(request.body) as Map<String, dynamic>);
      }
      final file = limits ? 'colombo_speed_limits' : 'colombo_route';
      return http.Response.bytes(
        File('test/data/$file.json').readAsBytesSync(),
        200,
      );
    });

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
