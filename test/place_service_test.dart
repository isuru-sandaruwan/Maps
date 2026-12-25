import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maps/config.dart';
import 'package:maps/models/category.dart';
import 'package:maps/models/place.dart';
import 'package:maps/services/place_ranking.dart';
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
                'county': 'Colombo District',
                'country': 'Sri Lanka',
                'countrycode': 'LK',
              },
            },
            {'geometry': null, 'properties': <String, dynamic>{}},
            {
              'geometry': {
                'coordinates': [79.9, 9.8],
              },
              'properties': {
                'name': 'Fuel abroad',
                'country': 'India',
                'countrycode': 'IN',
              },
            },
          ],
        });
      }),
    );
    final found = await service.search(' fuel ', 6.9, 79.8);
    expect(asked.queryParameters, containsPair('q', 'fuel'));
    expect(asked.queryParameters, containsPair('lat', '6.9'));
    expect(asked.queryParameters, containsPair('bbox', '79.5,5.85,81.95,9.9'));
    expect(found, hasLength(1));
    expect(found.single.name, 'කොළඹ Fuel');
    expect(found.single.kind, 'Fuel station');
    expect(found.single.address, '12 Galle Road, Colombo, Colombo District');
    expect(found.single.id, 'N7');
  });

  test('the search area holds all of Sri Lanka and no land of India', () {
    const area = Config.searchArea;
    bool inside(double lat, double lon) =>
        lat > area.south &&
        lat < area.north &&
        lon > area.west &&
        lon < area.east;
    for (final (name, lat, lon) in [
      ('Point Pedro', 9.835, 80.212),
      ('Dondra Head', 5.918, 80.591),
      ('Talaimannar', 9.108, 79.730),
      ('Delft', 9.52, 79.69),
      ('Pottuvil', 6.87, 81.84),
    ]) {
      expect(inside(lat, lon), isTrue, reason: name);
    }
    for (final (name, lat, lon) in [
      ('Dhanushkodi', 9.152, 79.446),
      ('Rameswaram', 9.288, 79.313),
      ('Vedaranyam', 10.374, 79.850),
      ('Point Calimere', 10.287, 79.866),
    ]) {
      expect(inside(lat, lon), isFalse, reason: name);
    }
  });

  group('suggestions seen from Colombo', () {
    Place place(
      String name,
      String kind,
      double lat,
      double lon, [
      String a = '',
    ]) => Place(
      name: name,
      kind: kind,
      latitude: lat,
      longitude: lon,
      address: a,
    );
    List<String> ranked(String typed, List<Place> found) => [
      for (final p in rankPlaces(found, typed, 6.927, 79.861))
        '${p.name} ${p.kind}',
    ];

    test('the town comes before shops and roads named after it', () {
      final found = [
        place('Kandy Road', 'Road', 6.96, 79.9),
        place('New Kandy Bakers', 'Bakery shop', 6.93, 79.86),
        place('Kandy', 'City', 7.293, 80.635),
      ];
      expect(ranked('kandy', found).first, 'Kandy City');
      expect(ranked('kan', found).first, 'Kandy City');
      expect(ranked('kandy r', found).first, 'Kandy Road Road');
    });

    test('the nearest of equal names comes first, without repeats', () {
      final found = [
        place('Food City', 'Supermarket', 7.29, 80.63, 'Kandy'),
        place('Food City', 'Supermarket', 6.93, 79.87, 'Colombo'),
        place('Food City', 'Supermarket', 6.931, 79.87, 'Colombo'),
      ];
      final result = rankPlaces(found, 'food city', 6.927, 79.861);
      expect(result.map((p) => p.address), ['Colombo', 'Kandy']);
    });

    test('a typed town picks the shop there', () {
      final found = [
        place('Food City Express', 'Supermarket', 6.93, 79.87, 'Colombo'),
        place('Food City', 'Supermarket', 6.93, 79.87, 'Colombo'),
        place('Food City', 'Supermarket', 7.29, 80.63, 'Kandy'),
      ];
      final result = rankPlaces(found, 'food city kandy', 6.927, 79.861);
      expect(result.first.address, 'Kandy');
    });

    test("other spellings keep the order of the server", () {
      final found = [
        place('Kollupitiya', 'Suburb', 6.91, 79.85),
        place('Old Shop', 'Shop', 6.92, 79.86),
        place('Colpetty Stores', 'Shop', 6.91, 79.85),
      ];
      expect(ranked('colpetty', found), [
        'Colpetty Stores Shop',
        'Kollupitiya Suburb',
        'Old Shop Shop',
      ]);
      expect(
        ranked('anuradapura', [
          place('Anuradhapura', 'City', 8.33, 80.4),
          place('Anura Stores', 'Shop', 6.92, 79.86),
        ]).first,
        'Anuradhapura City',
      );
    });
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
