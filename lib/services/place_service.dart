import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/category.dart';
import '../models/place.dart';
import 'place_ranking.dart';

/// Thrown when a place server can't be reached or refuses the request.
class PlaceServiceException implements Exception {
  const PlaceServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Finds places, addresses and place details.
class PlaceService {
  PlaceService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 20);

  // Browsers don't let a page set its own User-Agent.
  static const _headers = kIsWeb
      ? <String, String>{}
      : {'User-Agent': Config.userAgent};

  /// Places in Sri Lanka that match [text], the likeliest first. Of equally
  /// good matches, those near the given point come first.
  Future<List<Place>> search(String text, double lat, double lon) async {
    final query = text.trim();
    if (query.isEmpty) return const [];
    const area = Config.searchArea;
    final uri = Uri.parse('${Config.searchUrl}/api/').replace(
      queryParameters: {
        'q': query,
        'lat': '$lat',
        'lon': '$lon',
        'limit': '40',
        'bbox': '${area.west},${area.south},${area.east},${area.north}',
        'lang': 'en',
      },
    );
    final found = await _photon(uri, country: Config.searchCountry);
    return rankPlaces(found, query, lat, lon).take(15).toList();
  }

  /// The address nearest to a point, or null where nothing is mapped.
  Future<Place?> reverse(double lat, double lon) async {
    final uri = Uri.parse('${Config.searchUrl}/reverse')
        .replace(queryParameters: {'lat': '$lat', 'lon': '$lon', 'lang': 'en'});
    return (await _photon(uri)).firstOrNull;
  }

  /// Places of a category within [radius] metres, nearest first.
  Future<List<Place>> nearby(
    PlaceCategory category,
    double lat,
    double lon, {
    int radius = 5000,
  }) async {
    final body = category.filters
        .map((f) => 'nwr$f["name"](around:$radius,$lat,$lon);')
        .join();
    final places = await _overpass(
      '[out:json][timeout:15];($body);out tags center 200;',
    );
    places.sort(
      (a, b) => a.distanceTo(lat, lon).compareTo(b.distanceTo(lat, lon)),
    );
    return places.take(50).toList();
  }

  /// [place] with its phone, website and opening hours where they are known.
  Future<Place> details(Place place) async {
    final type = switch (place.osmType) {
      'N' => 'node',
      'W' => 'way',
      'R' => 'relation',
      _ => null,
    };
    if (type == null || place.osmId == null) return place;
    final found = await _overpass(
      '[out:json][timeout:10];$type(${place.osmId});out tags center;',
    );
    return found.isEmpty ? place : place.withDetailsFrom(found.first);
  }

  /// The places in a Photon answer, without those known to be outside
  /// [country].
  Future<List<Place>> _photon(Uri uri, {String? country}) async {
    final json = await _send(() => _client.get(uri, headers: _headers));
    return _objects(json['features'])
        .where((feature) {
          final code = (feature['properties'] as Map?)?['countrycode'];
          return country == null || code == null || code == country;
        })
        .map(Place.fromPhoton)
        .nonNulls
        .toList();
  }

  Future<List<Place>> _overpass(String query) async {
    final json = await _send(
      () => _client.post(
        Uri.parse(Config.overpassUrl),
        headers: _headers,
        body: {'data': query},
      ),
    );
    return _objects(json['elements']).map(Place.fromOverpass).nonNulls.toList();
  }

  Iterable<Map<String, dynamic>> _objects(Object? list) =>
      list is List ? list.whereType<Map<String, dynamic>>() : const [];

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
  ) async {
    final http.Response response;
    try {
      response = await request().timeout(_timeout);
    } on Exception {
      throw const PlaceServiceException(
        'No connection. Check your internet and try again.',
      );
    }
    if (response.statusCode != 200) {
      throw PlaceServiceException(
        response.statusCode == 429 || response.statusCode == 504
            ? 'The place server is busy. Try again in a moment.'
            : 'The place server had a problem (${response.statusCode}).',
      );
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes))
          as Map<String, dynamic>;
    } on Object {
      throw const PlaceServiceException('The place server sent a bad answer.');
    }
  }
}
