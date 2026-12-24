import 'dart:convert';

import 'config.dart';

/// Colours of the map itself.
class MapPalette {
  const MapPalette({
    required this.land,
    required this.built,
    required this.green,
    required this.water,
    required this.building,
    required this.road,
    required this.roadCasing,
    required this.mainRoad,
    required this.mainRoadCasing,
    required this.rail,
    required this.text,
    required this.minorText,
    required this.waterText,
    required this.halo,
  });

  final String land, built, green, water, building, road, roadCasing;
  final String mainRoad, mainRoadCasing, rail;
  final String text, minorText, waterText, halo;

  static const day = MapPalette(
    land: '#d9dfe6',
    built: '#d2d9e1',
    green: '#bddbbd',
    water: '#93c3e8',
    building: '#c4ccd6',
    road: '#f1f4f7',
    roadCasing: '#b4bdc9',
    mainRoad: '#f8d78c',
    mainRoadCasing: '#d9ac4b',
    rail: '#a4adba',
    text: '#2b3038',
    minorText: '#525b69',
    waterText: '#2f6897',
    halo: '#eef1f5',
  );

  static const night = MapPalette(
    land: '#1c2027',
    built: '#20252d',
    green: '#1d2f29',
    water: '#13273b',
    building: '#2a303a',
    road: '#3a424e',
    roadCasing: '#15181d',
    mainRoad: '#5d5439',
    mainRoadCasing: '#23201a',
    rail: '#39414c',
    text: '#e3e7ed',
    minorText: '#97a1b0',
    waterText: '#5b8db8',
    halo: '#15181d',
  );
}

/// Layer whose features are places a person can tap.
const poiLayerId = 'poi';

/// Builds the map style as JSON, for vector tiles in the OpenMapTiles layout.
String buildMapStyle({
  required bool night,
  bool buildings3d = true,
  bool showPlaces = true,
  bool showTraffic = false,
}) {
  final c = night ? MapPalette.night : MapPalette.day;
  const name = [
    'coalesce',
    ['get', 'name:en'],
    ['get', 'name:latin'],
    ['get', 'name'],
  ];

  Object byZoom(List<num> stops) => [
    'interpolate', ['exponential', 1.5], ['zoom'], ...stops, //
  ];
  Object isClass(List<String> classes) => [
    'match', ['get', 'class'], classes, true, false, //
  ];
  Map<String, Object> layer(
    String id,
    String type,
    String source, {
    Object? filter,
    num? minzoom,
    num? maxzoom,
    Map<String, Object> layout = const {},
    Map<String, Object> paint = const {},
  }) => {
    'id': id,
    'type': type,
    'source': 'map',
    'source-layer': source,
    'filter': ?filter,
    'minzoom': ?minzoom,
    'maxzoom': ?maxzoom,
    'layout': layout,
    'paint': paint,
  };
  Map<String, Object> label(
    String id,
    String source, {
    Object? filter,
    num? minzoom,
    num? maxzoom,
    required Object size,
    String? color,
    bool bold = false,
    Object text = name,
    Map<String, Object> layout = const {},
  }) => layer(
    id,
    'symbol',
    source,
    filter: filter,
    minzoom: minzoom,
    maxzoom: maxzoom,
    layout: {
      'text-field': text,
      'text-font': [bold ? 'Noto Sans Bold' : 'Noto Sans Regular'],
      'text-size': size,
      'text-max-width': 8,
      ...layout,
    },
    paint: {
      'text-color': color ?? c.text,
      'text-halo-color': c.halo,
      'text-halo-width': 1.4,
    },
  );
  List<Map<String, Object>> road(
    String id,
    List<String> classes,
    num minzoom,
    List<num> width, {
    bool main = false,
  }) => [
    for (final casing in [true, false])
      layer(
        casing ? '$id-casing' : id,
        'line',
        'transportation',
        filter: isClass(classes),
        minzoom: minzoom,
        layout: {'line-cap': 'round', 'line-join': 'round'},
        paint: {
          'line-color': casing
              ? (main ? c.mainRoadCasing : c.roadCasing)
              : (main ? c.mainRoad : c.road),
          'line-width': byZoom([
            for (final (i, v) in width.indexed)
              i.isOdd && casing ? v + (v < 2 ? 0.8 : 2) : v,
          ]),
        },
      ),
  ];
  final roads = [
    ...road(
      'road-minor',
      ['minor', 'service', 'track'],
      13,
      [13, 1, 16, 6, 19, 26],
    ),
    ...road(
      'road-medium',
      ['secondary', 'tertiary'],
      9,
      [9, 0.6, 14, 4, 19, 34],
    ),
    ...road(
      'road-primary',
      ['primary', 'trunk'],
      6,
      [6, 0.6, 12, 3, 19, 40],
      main: true,
    ),
    ...road(
      'road-motorway',
      ['motorway'],
      5,
      [5, 0.8, 12, 4, 19, 44],
      main: true,
    ),
  ];

  return jsonEncode({
    'version': 8,
    'name': night ? 'Night' : 'Day',
    'glyphs': Config.glyphsUrl,
    'sources': {
      'map': {
        'type': 'vector',
        'url': Config.tilesUrl,
        'attribution': '© OpenMapTiles © OpenStreetMap contributors',
      },
      if (showTraffic)
        'traffic': {
          'type': 'vector',
          'url': 'mapbox://mapbox.mapbox-traffic-v1',
        },
    },
    'layers': [
      {
        'id': 'background',
        'type': 'background',
        'paint': {'background-color': c.land},
      },
      layer(
        'built',
        'fill',
        'landuse',
        filter: isClass(['residential', 'commercial', 'industrial', 'retail']),
        paint: {'fill-color': c.built},
      ),
      layer(
        'landcover',
        'fill',
        'landcover',
        filter: isClass(['wood', 'grass', 'wetland']),
        paint: {'fill-color': c.green, 'fill-opacity': 0.7},
      ),
      layer(
        'park',
        'fill',
        'park',
        paint: {'fill-color': c.green, 'fill-opacity': 0.7},
      ),
      layer('water', 'fill', 'water', paint: {'fill-color': c.water}),
      layer(
        'waterway',
        'line',
        'waterway',
        paint: {
          'line-color': c.water,
          'line-width': byZoom([8, 0.5, 18, 8]),
        },
      ),
      layer(
        'runway',
        'line',
        'aeroway',
        minzoom: 11,
        paint: {
          'line-color': c.road,
          'line-width': byZoom([11, 1, 16, 20]),
        },
      ),
      if (!buildings3d)
        layer(
          'building',
          'fill',
          'building',
          minzoom: 14,
          paint: {'fill-color': c.building},
        ),
      layer(
        'path',
        'line',
        'transportation',
        filter: isClass(['path']),
        minzoom: 15,
        paint: {
          'line-color': c.rail,
          'line-width': 1.5,
          'line-dasharray': [2, 1.5],
        },
      ),
      // Every casing goes under every road, so that junctions look joined.
      ...roads.where((l) => (l['id']! as String).endsWith('-casing')),
      ...roads.where((l) => !(l['id']! as String).endsWith('-casing')),
      if (showTraffic) _trafficLayer(night),
      layer(
        'rail',
        'line',
        'transportation',
        filter: isClass(['rail', 'transit']),
        minzoom: 11,
        paint: {
          'line-color': c.rail,
          'line-width': 1.6,
          'line-dasharray': [4, 2],
        },
      ),
      layer(
        'border',
        'line',
        'boundary',
        filter: [
          '==',
          ['get', 'admin_level'],
          2,
        ],
        paint: {'line-color': c.minorText, 'line-width': 1},
      ),
      if (buildings3d)
        layer(
          'building-3d',
          'fill-extrusion',
          'building',
          minzoom: 14,
          paint: {
            'fill-extrusion-color': c.building,
            'fill-extrusion-height': [
              'coalesce',
              ['get', 'render_height'],
              5,
            ],
            'fill-extrusion-base': [
              'coalesce',
              ['get', 'render_min_height'],
              0,
            ],
            'fill-extrusion-opacity': 0.85,
          },
        ),
      label(
        'road-name',
        'transportation_name',
        minzoom: 13,
        size: 12,
        color: c.minorText,
        layout: {'symbol-placement': 'line'},
      ),
      label(
        'road-number',
        'transportation_name',
        filter: ['has', 'ref'],
        minzoom: 9,
        maxzoom: 15,
        size: 10.5,
        bold: true,
        text: ['get', 'ref'],
        layout: {'symbol-spacing': 400},
      ),
      label('water-name', 'water_name', size: 12, color: c.waterText),
      if (showPlaces) ...[
        layer(
          poiLayerId,
          'circle',
          'poi',
          minzoom: 15,
          filter: [
            'all',
            ['has', 'name'],
            [
              '<=',
              ['get', 'rank'],
              25,
            ],
          ],
          paint: {
            'circle-radius': 5,
            'circle-stroke-width': 1.5,
            'circle-stroke-color': c.halo,
            'circle-color': [
              'match', ['get', 'class'], //
              ['restaurant', 'fast_food', 'bar', 'beer'], '#ff7a33',
              ['cafe', 'ice_cream', 'bakery'], '#b7793f',
              ['hospital', 'pharmacy', 'doctors', 'dentist'], '#f0476b',
              ['shop', 'grocery', 'clothing_store', 'mall'], '#14b87a',
              ['lodging'], '#8a5cf6',
              ['park', 'garden', 'golf'], '#4caf50',
              ['bus', 'railway', 'fuel', 'parking'], '#2f7bff',
              '#7d8796',
            ],
          },
        ),
        label(
          'poi-name',
          'poi',
          minzoom: 15.5,
          filter: [
            'all',
            ['has', 'name'],
            [
              '<=',
              ['get', 'rank'],
              25,
            ],
          ],
          size: 11.5,
          color: c.minorText,
          layout: {
            'text-anchor': 'top',
            'text-offset': [0, 0.7],
            'text-optional': true,
          },
        ),
      ],
      label(
        'suburb',
        'place',
        filter: isClass(['suburb', 'quarter', 'neighbourhood', 'village']),
        minzoom: 11,
        maxzoom: 16,
        size: 13,
        color: c.minorText,
      ),
      label(
        'town',
        'place',
        filter: isClass(['town']),
        minzoom: 8,
        maxzoom: 15,
        size: 14,
      ),
      label(
        'city',
        'place',
        filter: isClass(['city']),
        minzoom: 4,
        maxzoom: 14,
        size: [
          'interpolate',
          ['linear'],
          ['zoom'],
          4,
          12,
          12,
          20,
        ],
        bold: true,
      ),
      label(
        'country',
        'place',
        filter: isClass(['country']),
        maxzoom: 7,
        size: 14,
        bold: true,
      ),
    ],
  });
}

/// Colours for how busy a road is, from free to standing still.
const trafficColors = {
  'low': '#22a860',
  'moderate': '#f5a623',
  'heavy': '#e5402f',
  'severe': '#8f1a1a',
};

/// Mapbox's live traffic, drawn beside the middle line of each road.
Map<String, Object> _trafficLayer(bool night) => {
  'id': 'traffic',
  'type': 'line',
  'source': 'traffic',
  'source-layer': 'traffic',
  'minzoom': 8,
  'layout': {'line-cap': 'round', 'line-join': 'round'},
  'paint': {
    'line-color': [
      'match',
      ['get', 'congestion'],
      for (final MapEntry(:key, :value) in trafficColors.entries) ...[
        key,
        value,
      ],
      '#9aa3af',
    ],
    'line-width': [
      'interpolate', ['exponential', 1.5], ['zoom'], //
      8, 0.8, 13, 2, 18, 8,
    ],
    'line-offset': [
      'interpolate', ['exponential', 1.5], ['zoom'], //
      10, 0.5, 13, 1.5, 18, 8,
    ],
    'line-opacity': night ? 0.75 : 0.9,
  },
};
