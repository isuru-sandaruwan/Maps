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
}
