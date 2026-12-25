import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/trip_route.dart';

class RouteException implements Exception {
  const RouteException(this.message);
  final String message;

  @override
  String toString() => message;
}

abstract interface class RouteService {
  /// Routes through all [points] in the traffic there is now, the best first.
  ///
  /// The points numbered in [passing] only lead the way: nobody stops there.
  /// With [clearAhead] a moving vehicle gets no turn within so many metres.
  Future<List<TripRoute>> routes(
    List<GeoPoint> points, {
    TravelMode mode,
    bool avoidTolls,
    bool avoidHighways,
    bool alternatives,
    double? heading,
    double? clearAhead,
    Set<int> passing,
  });
}

/// Asks Mapbox, through its Navigation SDK on the Android side.
class MapboxRouteService implements RouteService {
  static const channel = MethodChannel('maps/routes');

  @override
  Future<List<TripRoute>> routes(
    List<GeoPoint> points, {
    TravelMode mode = TravelMode.driving,
    bool avoidTolls = false,
    bool avoidHighways = false,
    bool alternatives = true,
    double? heading,
    double? clearAhead,
    Set<int> passing = const {},
  }) async {
    final List<String>? found;
    try {
      found = await channel
          .invokeListMethod<String>('routes', {
            'points': [
              for (final p in points) [p.longitude, p.latitude],
            ],
            'stops': passing.isEmpty
                ? null
                : [
                    for (var i = 0; i < points.length; i++)
                      if (!passing.contains(i)) i,
                  ],
            'profile': mode.code,
            'alternatives': alternatives,
            'heading': heading == null ? null : heading % 360,
            'clearAhead': mode.isMotor && clearAhead != null
                ? clearAhead.clamp(1.0, 1000.0)
                : null,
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
      // Long routes take a while to read, which would hold up the map.
      return await compute(_read, found);
    } on Object {
      throw const RouteException('Mapbox sent a route that could not be read.');
    }
  }

  static List<TripRoute> _read(List<String> texts) => [
    for (final text in texts)
      TripRoute.fromMapbox(jsonDecode(text) as Map<String, dynamic>),
  ];
}
