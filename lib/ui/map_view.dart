import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../map_style.dart';
import '../models/place.dart';
import '../models/trip_route.dart';
import 'theme.dart';

/// The camera behind the vehicle. Leaving out [top] logical pixels moves the
/// vehicle down on the screen, to show more of the road ahead.
typedef VehicleView = ({
  GeoPoint point,
  double bearing,
  double zoom,
  double pitch,
  double top,
});

/// The map, with the result dots and the pin of the selected place on it.
class MapView extends StatefulWidget {
  const MapView({
    super.key,
    required this.style,
    required this.showPlaces,
    required this.showLocation,
    required this.results,
    required this.resultColor,
    required this.selected,
    required this.onPlaceTap,
    required this.onEmptyTap,
    required this.onLongPress,
    required this.onGesture,
    this.routes = const [],
    this.selectedRoute = 0,
    this.stops = const [],
    this.onRouteTap,
    this.showCompass = true,
    this.creditBottom = 0,
  });

  final String style;

  /// Whether [style] includes the layer of tappable places.
  final bool showPlaces;
  final bool showLocation;
  final List<Place> results;
  final Color resultColor;
  final Place? selected;
  final ValueChanged<Place> onPlaceTap;
  final VoidCallback onEmptyTap;
  final void Function(double latitude, double longitude) onLongPress;

  /// Called when the person moves the map by hand.
  final VoidCallback onGesture;
  final bool showCompass;

  /// How far above the bottom Mapbox's logo and data credit stand.
  final double creditBottom;

  /// Routes to draw, with [selectedRoute] standing out.
  final List<TripRoute> routes;
  final int selectedRoute;

  /// Places on the way, drawn with their number.
  final List<Place> stops;

  /// Called with the place in [routes] of a paler route that was tapped.
  final ValueChanged<int>? onRouteTap;

  @override
  State<MapView> createState() => MapViewState();
}

class MapViewState extends State<MapView> {
  static const _results = 'results', _selected = 'selected', _pin = 'pin';
  static const _otherRoutes = 'route-others', _route = 'route';
  static const _passed = 'route-passed', _passedEnd = 'route-passed-end';
  static const _chevron = 'chevron', _stops = 'stops';
  static const _vehicle = 'vehicle';

  mb.MapboxMap? _map;
  bool _styleReady = false;
  final _gestures = <StreamSubscription<Object?>>[];
  GeoPoint _centre = (
    latitude: Config.startLatitude,
    longitude: Config.startLongitude,
  );
  double _zoom = 13;

  GeoPoint get centre => _centre;
  double get zoom => _zoom;

  static mb.Point _point(GeoPoint p) =>
      mb.Point(coordinates: mb.Position(p.longitude, p.latitude));

  static mb.MbxEdgeInsets _insets({
    double top = 0,
    double side = 0,
    double bottom = 0,
  }) => mb.MbxEdgeInsets(top: top, left: side, bottom: bottom, right: side);

  static mb.MapAnimationOptions _over(int milliseconds) =>
      mb.MapAnimationOptions(duration: milliseconds);

  Future<void> moveTo(double latitude, double longitude, {double? zoom}) async {
    await _map?.easeTo(
      mb.CameraOptions(
        center: _point((latitude: latitude, longitude: longitude)),
        zoom: zoom ?? max(_zoom, 15),
        padding: _insets(),
      ),
      _over(600),
    );
  }

  static mb.CameraOptions _behind(VehicleView view) => mb.CameraOptions(
    center: _point(view.point),
    bearing: view.bearing,
    zoom: view.zoom,
    pitch: view.pitch,
    padding: _insets(top: view.top),
  );

  /// Flies to [view], to follow the vehicle from there.
  Future<void> flyBehind(VehicleView view, int milliseconds) async =>
      _map?.easeTo(_behind(view), _over(milliseconds));

  bool _following = false;

  /// Shows [view] at once. Called for every picture on the screen, so it skips
  /// those that come faster than the map can take them.
  Future<void> follow(VehicleView view) async {
    if (_following) return;
    _following = true;
    try {
      await _map?.setCamera(_behind(view));
    } on Exception catch (e) {
      debugPrint('Map did not move: $e');
    } finally {
      _following = false;
    }
  }

  /// Flat and facing north, like a paper map.
  Future<void> flatten() async {
    await _map?.easeTo(
      mb.CameraOptions(pitch: 0, bearing: 0, padding: _insets()),
      _over(300),
    );
  }

  Future<void> setTilted(bool tilted) async {
    await _map?.easeTo(mb.CameraOptions(pitch: tilted ? 55 : 0), _over(300));
  }

  /// Zooms so that all [places] fit in the part of the map above the panel.
  Future<void> fit(List<Place> places, double panelHeight) async {
    if (places.length == 1) {
      return moveTo(places.first.latitude, places.first.longitude);
    }
    return fitPoints([
      for (final p in places) (latitude: p.latitude, longitude: p.longitude),
    ], panelHeight);
  }

  /// Shows all [points], flat and facing north, clear of what is over the map.
  Future<void> fitPoints(
    List<GeoPoint> points,
    double panelHeight, {
    double top = 90,
    double side = 48,
  }) async {
    final map = _map;
    if (map == null || points.isEmpty) return;
    final lats = points.map((p) => p.latitude);
    final lons = points.map((p) => p.longitude);
    final camera = await map.cameraForCoordinatesPadding(
      [
        _point((latitude: lats.reduce(min), longitude: lons.reduce(min))),
        _point((latitude: lats.reduce(max), longitude: lons.reduce(max))),
      ],
      mb.CameraOptions(pitch: 0, bearing: 0, padding: _insets()),
      _insets(top: top, side: side, bottom: panelHeight + 40),
      17,
      null,
    );
    camera
      ..pitch = 0
      ..bearing = 0;
    await map.easeTo(camera, _over(700));
  }

  void _onCreated(mb.MapboxMap map) {
    _map = map;
    for (final gesture in [
      map.gestures.pan,
      map.gestures.zoom,
      map.gestures.rotate,
      map.gestures.pitch,
    ]) {
      _gestures.add(
        gesture.gestureEvents
            .where((e) => e.gestureState == mb.GestureState.started)
            .listen((_) => widget.onGesture()),
      );
    }
    map
      ..addInteraction(mb.TapInteraction.onMap(_onTap))
      ..addInteraction(
        mb.LongTapInteraction.onMap((at) {
          final position = at.point.coordinates;
          widget.onLongPress(position.lat.toDouble(), position.lng.toDouble());
        }),
      );
    unawaited(map.scaleBar.updateSettings(mb.ScaleBarSettings(enabled: false)));
    unawaited(_updateLocation());
    unawaited(_updateOrnaments());
    unawaited(map.loadStyleJson(widget.style));
  }

  Future<void> _updateLocation() async => _map?.location.updateSettings(
    mb.LocationComponentSettings(
      enabled: widget.showLocation,
      puckBearingEnabled: true,
      puckBearing: mb.PuckBearing.HEADING,
      showAccuracyRing: true,
    ),
  );

  /// Mapbox's terms ask for its logo and the data credit to stay in view.
  Future<void> _updateOrnaments() async {
    final map = _map;
    if (map == null) return;
    await map.compass.updateSettings(
      mb.CompassSettings(
        enabled: widget.showCompass,
        position: mb.OrnamentPosition.TOP_LEFT,
        marginLeft: 16,
        marginTop: 60,
      ),
    );
    await map.logo.updateSettings(
      mb.LogoSettings(
        position: mb.OrnamentPosition.BOTTOM_LEFT,
        marginLeft: 14,
        marginBottom: widget.creditBottom,
      ),
    );
    await map.attribution.updateSettings(
      mb.AttributionSettings(
        position: mb.OrnamentPosition.BOTTOM_LEFT,
        marginLeft: 106,
        marginBottom: widget.creditBottom,
      ),
    );
  }

  @override
  void dispose() {
    for (final gesture in _gestures) {
      unawaited(gesture.cancel());
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(MapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new style drops everything drawn on the map; it is put back when the
    // style has loaded.
    if (oldWidget.style != widget.style) {
      _styleReady = false;
      unawaited(_map?.loadStyleJson(widget.style));
    }
    if (oldWidget.showLocation != widget.showLocation) {
      unawaited(_updateLocation());
    }
    if (oldWidget.showCompass != widget.showCompass ||
        oldWidget.creditBottom != widget.creditBottom) {
      unawaited(_updateOrnaments());
    }
    if (!_styleReady) return;
    if (!identical(oldWidget.results, widget.results) ||
        oldWidget.resultColor != widget.resultColor) {
      unawaited(_updateResults());
    }
    if (!identical(oldWidget.routes, widget.routes) ||
        oldWidget.selectedRoute != widget.selectedRoute) {
      unawaited(_updateRoutes());
    }
    if (!listEquals(
      [for (final p in oldWidget.stops) p.id],
      [for (final p in widget.stops) p.id],
    )) {
      unawaited(_updateStops());
    }
    if (oldWidget.selected?.id != widget.selected?.id) {
      unawaited(_updateSelected());
    }
  }

  Future<void> _onStyleLoaded() async {
    final map = _map, style = widget.style;
    if (map == null || !mounted) return;
    Future<void> image(String id, Uint8List png) =>
        map.addImage(id, 3, mb.StyleImage.bytes(png));
    Future<void> source(String id) => map.addStyleSource(
      id,
      jsonEncode({'type': 'geojson', 'data': _lines(const [])}),
    );
    Future<void> layer(Map<String, Object> layer, {String? below}) =>
        map.addStyleLayer(
          jsonEncode(layer),
          below == null ? null : mb.LayerPosition(below: below),
        );
    const onTop = {'icon-allow-overlap': true, 'icon-ignore-placement': true};
    try {
      await image(_pin, await _drawPin());
      await image(_chevron, await _drawChevron());
      await image(_vehicle, await _drawVehicle());
      // Routes go below the road names, which then stay readable.
      for (final (id, width) in [
        (_otherRoutes, 7.0),
        (_route, 10.0),
        (_passed, 10.0),
        (_passedEnd, 10.0),
      ]) {
        await source(id);
        for (final edge in [true, false]) {
          await layer({
            'id': edge ? '$id-edge' : id,
            'type': 'line',
            'source': id,
            'layout': {'line-cap': 'round', 'line-join': 'round'},
            'paint': {
              'line-color': ['get', edge ? 'edge' : 'color'],
              'line-width': edge ? width + 3 : width,
            },
          }, below: 'road-name');
        }
      }
      await layer({
        'id': _chevron,
        'type': 'symbol',
        'source': _route,
        'layout': {
          'icon-image': _chevron,
          'symbol-placement': 'line',
          'symbol-spacing': 70,
          'icon-rotation-alignment': 'map',
          ...onTop,
        },
      }, below: 'road-name');
      await source(_vehicle);
      await layer({
        'id': _vehicle,
        'type': 'symbol',
        'source': _vehicle,
        'layout': {
          'icon-image': _vehicle,
          'icon-rotate': ['get', 'bearing'],
          'icon-rotation-alignment': 'map',
          'icon-pitch-alignment': 'map',
          ...onTop,
        },
      });
      await source(_results);
      await layer({
        'id': _results,
        'type': 'circle',
        'source': _results,
        'paint': {
          'circle-radius': 8,
          'circle-color': ['get', 'color'],
          'circle-stroke-color': '#ffffff',
          'circle-stroke-width': 2.5,
        },
      });
      await source(_stops);
      await layer({
        'id': '$_stops-disc',
        'type': 'circle',
        'source': _stops,
        'paint': {
          'circle-radius': 12,
          'circle-color': '#e8590c',
          'circle-stroke-color': '#ffffff',
          'circle-stroke-width': 2.5,
        },
      });
      await layer({
        'id': _stops,
        'type': 'symbol',
        'source': _stops,
        'layout': {
          'text-field': ['get', 'number'],
          'text-font': ['Noto Sans Bold'],
          'text-size': 13,
          'text-allow-overlap': true,
          'text-ignore-placement': true,
        },
        'paint': {'text-color': '#ffffff'},
      });
      await source(_selected);
      await layer({
        'id': _selected,
        'type': 'symbol',
        'source': _selected,
        'layout': {'icon-image': _pin, 'icon-anchor': 'bottom', ...onTop},
      });
    } on Exception catch (e) {
      // Another style took over meanwhile, and calls this again when ready.
      if (style != widget.style) return;
      debugPrint('Map drawing failed: $e');
    }
    if (!mounted || style != widget.style) return;
    _styleReady = true;
    // The widget may have changed while the layers were being added.
    await _updateRoutes();
    await _updateStops();
    await _updateResults();
    await _updateSelected();
    final vehicle = _shownVehicle;
    _shownVehicle = null;
    if (vehicle != null) await showVehicle(vehicle);
  }

  Future<void> _setData(String source, Map<String, dynamic> data) async {
    try {
      await _map?.setStyleSourceProperty(source, 'data', jsonEncode(data));
    } on Exception catch (e) {
      debugPrint('Map data for $source was not set: $e');
    }
  }

  static const _plain = (color: '#2f7bff', edge: '#0f4fc4');
  static const _busy = {
    Traffic.low: (color: '#20b465', edge: '#0f7a41'),
    Traffic.moderate: (color: '#f7a823', edge: '#b87408'),
    Traffic.heavy: (color: '#ea4335', edge: '#a3241a'),
    Traffic.severe: (color: '#961c1c', edge: '#5e0d0d'),
  };

  Future<void> _updateRoutes() async {
    final chosen = widget.routes.elementAtOrNull(widget.selectedRoute);
    _passedPoints = 0;
    _drawingRoutes++;
    const others = (color: '#a9c3f0', edge: '#7f9fd6');
    await _setData(
      _otherRoutes,
      _lines(
        [
          for (final route in widget.routes)
            if (!identical(route, chosen)) (route.points, others),
        ],
        numbers: [
          for (final (i, route) in widget.routes.indexed)
            if (!identical(route, chosen)) i,
        ],
      ),
    );
    await _setData(
      _route,
      _lines(chosen == null ? const [] : _byTraffic(chosen)),
    );
    await _setData(_passed, _lines(const []));
    await _setData(_passedEnd, _lines(const []));
    _drawingRoutes--;
  }

  // How many points of the route the long grey line covers. A short one from
  // there to the vehicle changes all the time, which is much less to draw.
  int _passedPoints = 0;
  bool _passing = false;
  int _drawingRoutes = 0;

  /// Draws the first [metres] of the selected route in grey.
  Future<void> showTravelled(double metres) async {
    final route = widget.routes.elementAtOrNull(widget.selectedRoute);
    if (!_styleReady || _passing || _drawingRoutes > 0 || route == null) {
      return;
    }
    _passing = true;
    try {
      const look = (color: '#a9b0bb', edge: '#8b93a0');
      var next = _passedPoints;
      while (next < route.points.length && route.along[next] <= metres) {
        next++;
      }
      if (next - _passedPoints > 40 || _passedPoints == 0 && next > 1) {
        await _setData(
          _passed,
          _lines([(route.points.sublist(0, next), look)]),
        );
        // Another route may have come meanwhile, which starts afresh.
        if (!identical(
          route,
          widget.routes.elementAtOrNull(widget.selectedRoute),
        )) {
          return;
        }
        _passedPoints = next;
      }
      await _setData(
        _passedEnd,
        _lines([
          (
            [
              ...route.points.getRange(max(0, _passedPoints - 1), next),
              route.pointAt(metres),
            ],
            look,
          ),
        ]),
      );
    } finally {
      _passing = false;
    }
  }

  /// [route], cut where the traffic changes.
  static List<(List<GeoPoint>, ({String color, String edge}))> _byTraffic(
    TripRoute route,
  ) {
    final points = route.points, last = points.length - 1;
    Traffic at(int i) => route.traffic.elementAtOrNull(i) ?? Traffic.unknown;
    final pieces = <(List<GeoPoint>, ({String color, String edge}))>[];
    var piece = [points.first];
    for (var i = 0; i < last; i++) {
      piece.add(points[i + 1]);
      if (i + 1 == last || at(i + 1) != at(i)) {
        pieces.add((piece, _busy[at(i)] ?? _plain));
        piece = [points[i + 1]];
      }
    }
    return pieces;
  }

  ({GeoPoint point, double bearing})? _shownVehicle;
  bool _placingVehicle = false;

  /// Shows the arrow on the map, for while the camera isn't following it.
  Future<void> showVehicle(({GeoPoint point, double bearing})? vehicle) async {
    if (vehicle == null && _shownVehicle == null) return;
    // Skips pictures that come faster than the map can take them.
    if (_placingVehicle && vehicle != null) return;
    _shownVehicle = vehicle;
    if (!_styleReady) return;
    _placingVehicle = true;
    await _setData(_vehicle, {
      'type': 'FeatureCollection',
      'features': [
        if (vehicle != null)
          {
            'type': 'Feature',
            'geometry': {
              'type': 'Point',
              'coordinates': [vehicle.point.longitude, vehicle.point.latitude],
            },
            'properties': {'bearing': vehicle.bearing},
          },
      ],
    });
    _placingVehicle = false;
  }

  Future<void> _updateStops() => _setData(_stops, {
    'type': 'FeatureCollection',
    'features': [
      for (final (i, stop) in widget.stops.indexed)
        {
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [stop.longitude, stop.latitude],
          },
          'properties': {'number': '${i + 1}'},
        },
    ],
  });

  static Map<String, dynamic> _lines(
    List<(List<GeoPoint>, ({String color, String edge}))> lines, {
    List<int>? numbers,
  }) => {
    'type': 'FeatureCollection',
    'features': [
      for (final (i, (line, look)) in lines.indexed)
        if (line.length > 1)
          {
            'type': 'Feature',
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                for (final p in line) [p.longitude, p.latitude],
              ],
            },
            'properties': {
              'color': look.color,
              'edge': look.edge,
              'number': ?numbers?[i],
            },
          },
    ],
  };

  Future<void> _updateResults() =>
      _setData(_results, _collection(widget.results));

  Future<void> _updateSelected() =>
      _setData(_selected, _collection([?widget.selected]));

  Map<String, dynamic> _collection(List<Place> places) {
    final rgb = widget.resultColor.toARGB32() & 0xFFFFFF;
    return {
      'type': 'FeatureCollection',
      'features': [
        for (final place in places)
          {
            'type': 'Feature',
            'geometry': {
              'type': 'Point',
              'coordinates': [place.longitude, place.latitude],
            },
            'properties': {
              'place': place.id,
              'color': '#${rgb.toRadixString(16).padLeft(6, '0')}',
            },
          },
      ],
    };
  }

  Future<void> _onTap(mb.MapContentGestureContext tap) async {
    if (!_styleReady) return;
    final result = await _nearest(tap, _results);
    if (!mounted) return;
    final id = (result?['properties'] as Map?)?['place'];
    final known = widget.results.where((p) => p.id == id).firstOrNull;
    if (known != null) return widget.onPlaceTap(known);

    if (widget.onRouteTap case final onRouteTap?) {
      final lines = await _around(tap, _otherRoutes);
      if (!mounted) return;
      final number = (lines.firstOrNull?['properties'] as Map?)?['number'];
      if (number is num) return onRouteTap(number.toInt());
    }

    if (!widget.showPlaces) return widget.onEmptyTap();
    final poi = await _nearest(tap, poiLayerId);
    if (!mounted) return;
    final place = poi == null ? null : _placeFromTile(poi);
    if (place != null) {
      widget.onPlaceTap(place);
    } else {
      widget.onEmptyTap();
    }
  }

  static List<num>? _pointOf(Object? feature) {
    if (feature is! Map) return null;
    final coordinates = (feature['geometry'] as Map?)?['coordinates'];
    return coordinates is List &&
            coordinates.length >= 2 &&
            coordinates.every((c) => c is num)
        ? coordinates.cast<num>()
        : null;
  }

  /// The things of [layer] at the tap. A finger covers more than a point, so
  /// this looks in a square around it.
  Future<List<Map<dynamic, dynamic>>> _around(
    mb.MapContentGestureContext tap,
    String layer,
  ) async {
    const reach = 18.0;
    final at = tap.touchPosition;
    List<mb.QueriedRenderedFeature?>? found;
    try {
      found = await _map?.queryRenderedFeatures(
        mb.RenderedQueryGeometry.fromScreenBox(
          mb.ScreenBox(
            min: mb.ScreenCoordinate(x: at.x - reach, y: at.y - reach),
            max: mb.ScreenCoordinate(x: at.x + reach, y: at.y + reach),
          ),
        ),
        mb.RenderedQueryOptions(layerIds: [layer]),
      );
    } on Exception catch (e) {
      debugPrint('Map could not be searched: $e');
    }
    return [
      for (final f in found ?? const <mb.QueriedRenderedFeature?>[])
        ?f?.queriedFeature.feature,
    ];
  }

  /// The point of [layer] nearest to the tap.
  Future<Map<dynamic, dynamic>?> _nearest(
    mb.MapContentGestureContext tap,
    String layer,
  ) async {
    final here = tap.point.coordinates;
    double distance(Object? f) {
      final p = _pointOf(f)!;
      return pow(p[0] - here.lng, 2) + pow(p[1] - here.lat, 2) * 1.0;
    }

    final features = [
      for (final f in await _around(tap, layer))
        if (_pointOf(f) != null) f,
    ];
    if (features.isEmpty) return null;
    return features.reduce((a, b) => distance(a) <= distance(b) ? a : b);
  }

  static Place? _placeFromTile(Map<dynamic, dynamic> feature) {
    final point = _pointOf(feature)!;
    final tags = feature['properties'] as Map? ?? {};
    final name = tags['name:en'] ?? tags['name:latin'] ?? tags['name'];
    if (name == null) return null;
    return Place(
      name: '$name',
      latitude: point[1].toDouble(),
      longitude: point[0].toDouble(),
      kind: Place.describeKind(
        '${tags['class']}',
        '${tags['subclass'] ?? tags['class']}',
      ),
    );
  }

  /// A small white arrow pointing along the route.
  static Future<Uint8List> _drawChevron() => _draw(24, 24, (canvas) {
    canvas.drawPath(
      Path()
        ..moveTo(8, 5)
        ..lineTo(16, 12)
        ..lineTo(8, 19),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 4,
    );
  });

  static Future<Uint8List> _drawVehicle() =>
      _draw(180, 180, (canvas) => paintVehicle(canvas, const Size(180, 180)));

  static Future<Uint8List> _draw(
    int width,
    int height,
    void Function(Canvas canvas) paint,
  ) async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder));
    final image = await recorder.endRecording().toImage(width, height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  static Future<Uint8List> _drawPin() => _draw(108, 138, (canvas) {
    const centre = Offset(54, 52);
    final shape = Path()
      ..addOval(Rect.fromCircle(center: centre, radius: 42))
      ..moveTo(20, 76)
      ..quadraticBezierTo(42, 104, 54, 132)
      ..quadraticBezierTo(66, 104, 88, 76)
      ..close();
    canvas
      ..drawPath(
        shape,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(shape, Paint()..color = pinRed)
      ..drawCircle(centre, 16, Paint()..color = Colors.white);
  });

  @override
  Widget build(BuildContext context) => mb.MapWidget(
    styleUri: '', // The style comes as text once the map is there.
    viewport: _start,
    onMapCreated: _onCreated,
    onStyleLoadedListener: (_) => _onStyleLoaded(),
    onCameraChangeListener: (event) {
      final camera = event.cameraState, centre = camera.center.coordinates;
      _centre = (
        latitude: centre.lat.toDouble(),
        longitude: centre.lng.toDouble(),
      );
      _zoom = camera.zoom;
    },
    onMapLoadErrorListener: (error) => debugPrint('Map: ${error.message}'),
  );

  /// Only where the map opens; it isn't changed afterwards.
  static final _start = mb.CameraViewportState(
    center: _point((
      latitude: Config.startLatitude,
      longitude: Config.startLongitude,
    )),
    zoom: 13,
  );
}

/// A blue arrow in a pale circle, pointing up.
void paintVehicle(Canvas canvas, Size size) {
  final r = size.width / 2, centre = Offset(r, r);
  canvas
    ..drawCircle(centre, r, Paint()..color = const Color(0x401F6BFF))
    ..drawCircle(centre, r * 0.72, Paint()..color = Colors.white);
  final arrow = Path()
    ..moveTo(r, r * 0.42)
    ..lineTo(r * 1.45, r * 1.45)
    ..lineTo(r, r * 1.22)
    ..lineTo(r * 0.55, r * 1.45)
    ..close();
  canvas.drawPath(arrow, Paint()..color = accentBlue);
}

/// The same arrow as a widget, for the middle of a map that follows it.
class VehicleArrow extends StatelessWidget {
  const VehicleArrow({super.key});

  static const size = 60.0;

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: CustomPaint(size: Size.square(size), painter: _VehiclePainter()),
  );
}

class _VehiclePainter extends CustomPainter {
  const _VehiclePainter();

  @override
  void paint(Canvas canvas, Size size) => paintVehicle(canvas, size);

  @override
  bool shouldRepaint(_VehiclePainter oldDelegate) => false;
}
