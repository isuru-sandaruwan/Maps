import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/trip_route.dart';

class RouteException implements Exception {
  const RouteException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The speed limit between two points of a route, by their positions in
/// [TripRoute.points].
typedef SpeedZone = ({int from, int to, int kmh});

/// Finds routes, using a Valhalla server.
class RouteService {
  RouteService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Routes between two points, the best one first.
  Future<List<TripRoute>> routes(
    GeoPoint from,
    GeoPoint to, {
    TravelMode mode = TravelMode.driving,
    bool avoidTolls = false,
    bool avoidHighways = false,
    int alternatives = 2,
    double? heading,
  }) async {
    final json = await _post('route', {
      'locations': [
        {
          'lat': from.latitude,
          'lon': from.longitude,
          // Keeps a new route from starting with a U-turn while moving.
          if (heading != null) ...{
            'heading': heading.round() % 360,
            'heading_tolerance': 60,
          },
        },
        {'lat': to.latitude, 'lon': to.longitude},
      ],
      'costing': mode.code,
      if (mode.isMotor && (avoidTolls || avoidHighways))
        'costing_options': {
          mode.code: {
            if (avoidTolls) 'use_tolls': 0,
            if (avoidHighways) 'use_highways': 0,
          },
        },
      if (alternatives > 0) 'alternates': alternatives,
      'turn_lanes': true,
      'units': 'kilometers',
      'language': 'en-US',
    });
    try {
      return [
        TripRoute.fromValhalla(json['trip'] as Map<String, dynamic>),
        for (final other in json['alternates'] as List? ?? const [])
          TripRoute.fromValhalla(
            (other as Map<String, dynamic>)['trip'] as Map<String, dynamic>,
          ),
      ];
    } on Object {
      throw const RouteException('The route server sent a bad answer.');
    }
  }

  /// Speed limits along [route], where the map has them. Empty on any
  /// problem, because navigation works without them.
  Future<List<SpeedZone>> speedLimits(TripRoute route, TravelMode mode) async {
    try {
      final json = await _post('trace_attributes', {
        'shape': [
          for (final p in route.points) {'lat': p.latitude, 'lon': p.longitude},
        ],
        'costing': mode.code,
        'shape_match': 'edge_walk',
        'units': 'kilometers',
        'filters': {
          'attributes': [
            'edge.speed_limit',
            'edge.begin_shape_index',
            'edge.end_shape_index',
          ],
          'action': 'include',
        },
      });
      return [
        for (final edge in (json['edges'] as List).cast<Map<String, dynamic>>())
          // An unlimited road has the word "unlimited" here.
          if (edge['speed_limit'] case final num limit when limit > 0)
            (
              from: (edge['begin_shape_index'] as num).toInt(),
              to: (edge['end_shape_index'] as num).toInt(),
              kmh: limit.round(),
            ),
      ];
    } on Object {
      return const [];
    }
  }

  Future<Map<String, dynamic>> _post(String action, Object body) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('${Config.routeUrl}/$action'),
            headers: {
              // The server's owners ask every app to say what it is.
              if (!kIsWeb) 'X-Client-Id': Config.userAgent,
              if (!kIsWeb) 'User-Agent': Config.userAgent,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 25));
    } on Exception {
      throw const RouteException(
        'No connection. Check your internet and try again.',
      );
    }
    Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      json = null;
    }
    if (response.statusCode == 200 && json is Map<String, dynamic>) return json;
    if (response.statusCode == 429 || response.statusCode >= 500) {
      throw const RouteException(
        'The route server is busy. Try again in a moment.',
      );
    }
    throw RouteException(switch (json) {
      {'error_code': 154} => 'That is too far for this way of travelling.',
      {'error_code': 170 || 171 || 442} =>
        'No route found. There may be no mapped road between these places.',
      _ => 'The route could not be planned (${response.statusCode}).',
    });
  }
}
