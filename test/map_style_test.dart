import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:maps/map_style.dart';

void main() {
  test('styles have unique layers and follow the settings', () {
    List<String> ids(String style) => [
      for (final l in (jsonDecode(style) as Map)['layers'] as List)
        (l as Map)['id'] as String,
    ];
    for (final night in [true, false]) {
      final all = ids(buildMapStyle(night: night));
      expect(all.toSet(), hasLength(all.length));
      expect(all, containsAll(['building-3d', poiLayerId]));
    }
    final plain = ids(
      buildMapStyle(night: false, buildings3d: false, showPlaces: false),
    );
    expect(plain, contains('building'));
    expect(plain, isNot(contains(poiLayerId)));
    expect(plain, isNot(contains('traffic')));
    final busy = ids(buildMapStyle(night: false, showTraffic: true));
    // On the roads, under their names.
    expect(busy.indexOf('traffic'), greaterThan(busy.indexOf('road-motorway')));
    expect(busy.indexOf('traffic'), lessThan(busy.indexOf('road-name')));
  });

  test('satellite images lie under roads, traffic and names', () {
    for (final night in [true, false]) {
      final style = jsonDecode(
        buildMapStyle(night: night, showTraffic: true, satellite: true),
      ) as Map;
      final ids = [
        for (final l in style['layers'] as List) (l as Map)['id'] as String,
      ];
      expect(ids.toSet(), hasLength(ids.length));
      expect(ids.take(2), ['background', 'satellite']);
      // Nothing may cover the images, and routes go below the road names.
      expect(ids, isNot(contains('landcover')));
      expect(ids, isNot(contains('water')));
      expect(ids, isNot(contains('building-3d')));
      expect(ids, containsAll(['road-minor', 'traffic', 'road-name', 'city']));
      expect(style['sources'], contains('satellite'));
    }
    expect(buildMapStyle(night: false), isNot(contains('satellite')));
  });
}
