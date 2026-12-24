import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/trip_route.dart';

class RouteException implements Exception {
  const RouteException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class RouteService {
  /// Routes between two points in the traffic there is now, the best first.
  Future<List<TripRoute>> routes(
    GeoPoint from,
    GeoPoint to, {
    TravelMode mode,
    bool avoidTolls,
    bool avoidHighways,
    bool alternatives,
    double? heading,
  });
}

/// Asks Mapbox, through its Navigation SDK on the Android side.
class MapboxRouteService implements RouteService {
  static const channel = MethodChannel('maps/routes');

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
    final List<String>? found;
    try {
      found = await channel
          .invokeListMethod<String>('routes', {
            'from': [from.longitude, from.latitude],
            'to': [to.longitude, to.latitude],
            'profile': mode.code,
            'alternatives': alternatives,
            'heading': heading == null ? null : heading % 360,
            'exclude': [
              if (mode.isMotor && avoidTolls) 'toll',
              // Motorbikes are not allowed on Sri Lanka's expressways.
              if (mode == TravelMode.motorcycle ||
                  mode.isMotor && avoidHighways)
                'motorway',
            ],
          })
          .timeout(const Duration(seconds: 30));
    } on PlatformException catch (e) {
      throw RouteException(switch (e.code) {
        'AUTHENTICATION_ERROR' =>
          'Mapbox did not accept your key. Check it under Me.',
        'THROTTLING_ERROR' => 'Mapbox is busy. Try again in a moment.',
        'NETWORK_ERROR' || 'MISSING_TILES_ERROR' =>
          'No connection. Check your internet and try again.',
        'ROUTE_CREATION_ERROR' || 'INPUT_ERROR' =>
          'No route found. There may be no mapped road between these places.',
        _ => 'The route could not be planned (${e.code}).',
      });
    } on Exception {
      throw const RouteException(
        'No answer from Mapbox. Check your internet and try again.',
      );
    }
    if (found == null || found.isEmpty) {
      throw const RouteException(
        'No route found. There may be no mapped road between these places.',
      );
    }
    try {
      return [
        for (final route in found)
          TripRoute.fromMapbox(jsonDecode(route) as Map<String, dynamic>),
      ];
    } on Object {
      throw const RouteException('Mapbox sent a route that could not be read.');
    }
  }
}
