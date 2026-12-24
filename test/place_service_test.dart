import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maps/models/category.dart';
import 'package:maps/models/place.dart';
import 'package:maps/services/place_service.dart';

http.Response json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

void main() {
  test('search reads names and addresses and sends the map centre', () async {
    late Uri asked;
    final service = PlaceService(
      client: MockClient((request) async {
        asked = request.url;
        return json({
          'features': [
            {
              'geometry': {
                'coordinates': [79.84, 6.93],
              },
              'properties': {
                'osm_type': 'N',
                'osm_id': 7,
                'osm_key': 'amenity',
                'osm_value': 'fuel',
                'name': 'කොළඹ Fuel',
                'street': 'Galle Road',
                'housenumber': '12',
                'city': 'Colombo',
                'country': 'Sri Lanka',
              },
            },
            {'geometry': null, 'properties': <String, dynamic>{}},
          ],
        });
      }),
    );
    final found = await service.search(' fuel ', 6.9, 79.8);
    expect(asked.queryParameters, containsPair('q', 'fuel'));
    expect(asked.queryParameters, containsPair('lat', '6.9'));
    expect(found, hasLength(1));
    expect(found.single.name, 'කොළඹ Fuel');
    expect(found.single.kind, 'Fuel station');
    expect(found.single.address, '12 Galle Road, Colombo, Sri Lanka');
    expect(found.single.id, 'N7');
  });

  test('nearby lists named places, nearest first', () async {
    late String query;
    final service = PlaceService(
      client: MockClient((request) async {
        query = request.bodyFields['data']!;
        return json({
          'elements': [
            {
              'type': 'node',
              'id': 1,
              'lat': 6.95,
              'lon': 79.86,
              'tags': {'amenity': 'cafe', 'name': 'Far'},
            },
            {
              'type': 'way',
              'id': 2,
              'center': {'lat': 6.931, 'lon': 79.86},
              'tags': {'amenity': 'cafe', 'name': 'Near', 'phone': '+94 11'},
            },
            {
              'type': 'node',
              'id': 3,
              'lat': 6.93,
              'lon': 79.86,
              'tags': {'amenity': 'cafe'},
            },
          ],
        });
      }),
    );
    final cafes = PlaceCategory.all.firstWhere((c) => c.label == 'Cafes');
    final found = await service.nearby(cafes, 6.93, 79.86);
    expect(query, contains('nwr["amenity"="cafe"]["name"](around:5000,'));
    expect(found.map((p) => p.name), ['Near', 'Far']);
    expect(found.first.id, 'W2');
    expect(found.first.phone, '+94 11');
  });

  test('problems become messages a person can read', () async {
    for (final (client, text) in [
      (MockClient((_) async => http.Response('', 429)), 'busy'),
      (MockClient((_) async => http.Response('<html>', 200)), 'bad answer'),
      (
        MockClient((_) async => throw http.ClientException('offline')),
        'No connection',
      ),
    ]) {
      await expectLater(
        PlaceService(client: client).search('a', 0, 0),
        throwsA(
          isA<PlaceServiceException>().having(
            (e) => e.message,
            'message',
            contains(text),
          ),
        ),
      );
    }
  });

  test('kinds read as plain words', () {
    expect(Place.describeKind('highway', 'primary'), 'Road');
    expect(Place.describeKind('highway', 'bus_stop'), 'Bus stop');
    expect(Place.describeKind('shop', 'clothes'), 'Clothes shop');
    expect(Place.describeKind('building', 'yes'), 'Building');
  });

  test('distance and its text', () {
    const colombo = Place(name: 'C', latitude: 6.9271, longitude: 79.8612);
    // Kandy is about 94 km from Colombo in a straight line.
    expect(colombo.distanceTo(7.2906, 80.6337), closeTo(94000, 2000));
    expect(formatDistance(444), '440 m');
    expect(formatDistance(1530), '1.5 km');
    expect(formatDistance(94300), '94 km');
  });
}
