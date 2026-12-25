import 'dart:convert';

import 'config.dart';

/// Colours of the map itself.
class MapPalette {
  const MapPalette({
    required this.land,
    required this.built,
    required this.green,
    this.wood,
    this.sand,
    this.farm,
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

  /// Colours of their own for forests, beaches and fields, if any.
  final String? wood, sand, farm;

  MapPalette copyWith({
    String? land,
    String? built,
    String? green,
    String? water,
    String? building,
    String? road,
    String? roadCasing,
    String? mainRoad,
    String? mainRoadCasing,
    String? rail,
    String? waterText,
  }) => MapPalette(
    land: land ?? this.land,
    built: built ?? this.built,
    green: green ?? this.green,
    water: water ?? this.water,
    building: building ?? this.building,
    road: road ?? this.road,
    roadCasing: roadCasing ?? this.roadCasing,
    mainRoad: mainRoad ?? this.mainRoad,
    mainRoadCasing: mainRoadCasing ?? this.mainRoadCasing,
    rail: rail ?? this.rail,
    text: text,
    minorText: minorText,
    waterText: waterText ?? this.waterText,
    halo: halo,
  );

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

  /// The colours of nature: green land, sand-coloured houses, blue water.
  static const natural = MapPalette(
    land: '#dce3c4',
    built: '#e5dabf',
    green: '#a5cf8a',
    wood: '#86bb74',
    sand: '#f0dca4',
    farm: '#d3dda0',
    water: '#6bb8e6',
    building: '#dccbb0',
    road: '#f3eee1',
    roadCasing: '#b5a586',
    mainRoad: '#fccb5f',
    mainRoadCasing: '#cc922a',
    rail: '#94897a',
    text: '#2d2a24',
    minorText: '#544c40',
    waterText: '#155a8a',
    halo: '#f8f4e8',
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

  /// For what is drawn over satellite images: light, with dark edges.
  static const satellite = MapPalette(
    land: '#16242e',
    built: '#16242e',
    green: '#16242e',
    water: '#16242e',
    building: '#16242e',
    road: '#ffffff',
    roadCasing: '#16242e',
    mainRoad: '#ffdf8f',
    mainRoadCasing: '#16242e',
    rail: '#e3e7ed',
    text: '#ffffff',
    minorText: '#f0f3f7',
    waterText: '#cfe8ff',
    halo: '#11161c',
  );
}

/// Layer whose features are places a person can tap.
const poiLayerId = 'poi';

/// Builds the map style as JSON, for vector tiles in the OpenMapTiles layout.
///
/// With [satellite], images of the ground take the place of the drawn land and
/// buildings, and roads are thin and see-through. Otherwise [palette] can give
/// the map other colours than the usual ones.
///
/// [detailed] is for the 3D+ view: it adds road markings, bridges, light from
/// one side and haze in the distance.
String buildMapStyle({
  required bool night,
  bool buildings3d = true,
  bool showPlaces = true,
  bool showTraffic = false,
  bool satellite = false,
  MapPalette? palette,
  bool detailed = false,
}) {
  final c = satellite
      ? MapPalette.satellite
      : palette ?? (night ? MapPalette.night : MapPalette.day);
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
    for (final casing in [if (!satellite) true, false])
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
              i.isOdd && casing
                  ? v + (v < 2 ? 0.8 : 2)
                  : i.isOdd && satellite
                  ? v * 0.5
                  : v,
          ]),
          if (satellite) 'line-opacity': main ? 0.7 : 0.5,
        },
      ),
  ];
  // Close by, two-way roads and the halves of main roads get a line of dashes
  // along the middle.
  const twoWay = [
    '!=',
    ['get', 'oneway'],
    1,
  ];
  Map<String, Object> dashes(String id, {Object? only}) => layer(
    id,
    'line',
    'transportation',
    filter: [
      'all',
      [
        '!=',
        ['get', 'ramp'],
        1,
      ],
      [
        'any',
        isClass(['motorway', 'trunk', 'primary']),
        [
          'all',
          isClass(['secondary', 'tertiary', 'minor']),
          twoWay,
        ],
      ],
      ?only,
    ],
    minzoom: 16,
    paint: {
      'line-color': night ? '#aeb8c8' : '#8c96a5',
      'line-width': byZoom([16, 0.6, 19, 2.6]),
      'line-dasharray': [5, 6],
      'line-opacity': night ? 0.55 : 0.8,
    },
  );
  // Bridges and flyovers go over the other roads, with a shadow below them.
  const onBridge = [
    '==',
    ['get', 'brunnel'],
    'bridge',
  ];
  List<Map<String, Object>> bridges(List<Map<String, Object>> roads) => [
    layer(
      'bridge-shadow',
      'line',
      'transportation',
      filter: [
        'all',
        onBridge,
        isClass(['motorway', 'trunk', 'primary', 'secondary', 'tertiary']),
      ],
      minzoom: 14,
      paint: {
        'line-color': '#000000',
        'line-opacity': night ? 0.45 : 0.28,
        'line-blur': byZoom([14, 1, 19, 10]),
        'line-width': byZoom([14, 7, 19, 62]),
        'line-translate': [2, 5],
      },
    ),
    for (final road in roads)
      {
        ...road,
        'id': 'bridge-${road['id']}',
        'filter': ['all', onBridge, road['filter']!],
        'minzoom': 14,
        // Flat ends, so that a bridge meets the road without a bulge.
        'layout': {'line-cap': 'butt', 'line-join': 'round'},
      },
    dashes('bridge-dashes', only: onBridge),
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
    'name': '${satellite ? 'Satellite ' : ''}${night ? 'Night' : 'Day'}',
    // Light from one side, so that the walls of a building differ.
    if (detailed)
      'light': {
        'anchor': 'map',
        'position': [1.4, 210, 38],
        'intensity': 0.26,
      },
    // Far away, the tilted map fades into the sky.
    if (detailed)
      'fog': {
        'range': [2, 11],
        'color': satellite && !night ? '#c3d0d9' : c.land,
        'high-color': night ? '#0e1626' : '#a9c8ea',
        'space-color': night ? '#080c14' : '#c4dbf2',
        'horizon-blend': 0.06,
        'star-intensity': 0,
      },
    'glyphs': Config.glyphsUrl,
    'sources': {
      'map': {
        'type': 'vector',
        'url': Config.tilesUrl,
        'attribution': '© OpenMapTiles © OpenStreetMap contributors',
      },
      if (satellite)
        'satellite': {
          'type': 'raster',
          'url': 'mapbox://mapbox.satellite',
          'tileSize': 256,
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
      if (satellite)
        {
          'id': 'satellite',
          'type': 'raster',
          'source': 'satellite',
          // Bright images would dazzle a driver at night.
          'paint': {'raster-brightness-max': night ? 0.6 : 1},
        },
      if (!satellite) ...[
        layer(
          'built',
          'fill',
          'landuse',
          filter: isClass([
            'residential',
            'commercial',
            'industrial',
            'retail',
          ]),
          paint: {'fill-color': c.built},
        ),
        layer(
          'landcover',
          'fill',
          'landcover',
          filter: isClass(['wood', 'grass', 'wetland']),
          paint: {'fill-color': c.green, 'fill-opacity': 0.7},
        ),
        for (final (id, classes, color) in [
          ('wood', ['wood'], c.wood),
          ('sand', ['sand'], c.sand),
          ('farm', ['farmland'], c.farm),
        ])
          if (color != null)
            layer(
              id,
              'fill',
              'landcover',
              filter: isClass(classes),
              paint: {'fill-color': color, 'fill-opacity': 0.8},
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
      ],
      if (!buildings3d && !satellite)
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
      if (detailed && !satellite) ...[
        dashes('road-dashes'),
        ...bridges([
          ...roads.where((l) => (l['id']! as String).endsWith('-casing')),
          ...roads.where((l) => !(l['id']! as String).endsWith('-casing')),
        ]),
      ],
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
          if (satellite) 'line-opacity': 0.5,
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
      if (buildings3d && !satellite)
        layer(
          'building-3d',
          'fill-extrusion',
          'building',
          minzoom: 14,
          paint: {
            'fill-extrusion-color': c.building,
            if (detailed) 'fill-extrusion-ambient-occlusion-intensity': 0.35,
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
            'fill-extrusion-opacity': detailed ? 0.92 : 0.85,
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
