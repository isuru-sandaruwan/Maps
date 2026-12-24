import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../map_style.dart';
import '../models/place.dart';
import '../models/trip_route.dart';
import 'theme.dart';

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
    required this.onLocation,
    required this.onGesture,
    this.routes = const [],
    this.selectedRoute = 0,
    this.travelled,
    this.vehicle,
    this.showCompass = true,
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
  final void Function(double latitude, double longitude) onLocation;

  /// Called when the person moves the map by hand.
  final VoidCallback onGesture;
  final bool showCompass;

  /// Routes to draw, with [selectedRoute] standing out.
  final List<TripRoute> routes;
  final int selectedRoute;

  /// How far along the selected route the trip is, drawn in grey behind.
  final ({int segment, GeoPoint point})? travelled;

  /// The arrow on the map while the camera isn't following it.
  final ({GeoPoint point, double bearing})? vehicle;

  @override
  State<MapView> createState() => MapViewState();
}

class MapViewState extends State<MapView> {
  static const _results = 'results', _selected = 'selected', _pin = 'pin';
  static const _otherRoutes = 'route-others', _route = 'route';
  static const _passed = 'route-passed', _chevron = 'chevron';
  static const _vehicle = 'vehicle';

  MapLibreMapController? _map;
  bool _styleReady = false;
  CameraPosition _camera = const CameraPosition(
    target: LatLng(Config.startLatitude, Config.startLongitude),
    zoom: 13,
  );

  ({double latitude, double longitude}) get centre =>
      (latitude: _camera.target.latitude, longitude: _camera.target.longitude);

  double get zoom => _camera.zoom;

  Future<void> moveTo(double latitude, double longitude, {double? zoom}) async {
    await _map?.animateCamera(
      CameraUpdate.newLatLngZoom(
        LatLng(latitude, longitude),
        zoom ?? max(_camera.zoom, 15),
      ),
      duration: const Duration(milliseconds: 600),
    );
  }

  /// Moves the camera to [point] over about a second, which joins up with the
  /// next position from the phone into one smooth movement.
  Future<void> follow(
    GeoPoint point, {
    required double bearing,
    required double zoom,
    required bool tilted,
  }) async {
    await _map?.easeCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: LatLng(point.latitude, point.longitude),
          bearing: bearing,
          zoom: zoom,
          tilt: tilted ? 55 : 0,
        ),
      ),
      duration: const Duration(milliseconds: 1000),
      interpolation: CameraAnimationInterpolation.linear,
    );
  }

  /// Leaves out [top] logical pixels, which moves the centre down.
  Future<void> setTopPadding(double top) async => _map?.setPadding(top: top);

  /// Flat and facing north, like a paper map. This is a jump, because an
  /// animation would be cut short by the camera move that follows it.
  Future<void> flatten() async {
    await _map?.moveCamera(CameraUpdate.tiltTo(0));
    await _map?.moveCamera(CameraUpdate.bearingTo(0));
  }

  Future<void> setTilted(bool tilted) async {
    await _map?.animateCamera(CameraUpdate.tiltTo(tilted ? 55 : 0));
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

  Future<void> fitPoints(
    List<GeoPoint> points,
    double panelHeight, {
    double top = 90,
    double side = 48,
  }) async {
    if (points.isEmpty) return;
    final lats = points.map((p) => p.latitude);
    final lons = points.map((p) => p.longitude);
    await _map?.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(lats.reduce(min), lons.reduce(min)),
          northeast: LatLng(lats.reduce(max), lons.reduce(max)),
        ),
        left: side,
        right: side,
        top: top,
        bottom: panelHeight + 40,
      ),
    );
  }

  @override
  void didUpdateWidget(MapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new style drops everything drawn on the map; it is put back when the
    // style has loaded.
    if (oldWidget.style != widget.style) _styleReady = false;
    if (!_styleReady) return;
    if (!identical(oldWidget.results, widget.results) ||
        oldWidget.resultColor != widget.resultColor) {
      unawaited(_updateResults());
    }
    if (!identical(oldWidget.routes, widget.routes) ||
        oldWidget.selectedRoute != widget.selectedRoute ||
        oldWidget.travelled != widget.travelled) {
      unawaited(_updateRoutes());
    }
    if (oldWidget.vehicle != widget.vehicle) unawaited(_updateVehicle());
    if (oldWidget.selected?.id != widget.selected?.id) {
      unawaited(_updateSelected());
    }
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null || !mounted) return;
    await map.addImage(_pin, await _drawPin(), false, 3);
    await _addRouteLayers(map);
    await map.addGeoJsonSource(_results, _collection(widget.results));
    await map.addCircleLayer(
      _results,
      _results,
      const CircleLayerProperties(
        circleRadius: 8,
        circleColor: ['get', 'color'],
        circleStrokeColor: '#ffffff',
        circleStrokeWidth: 2.5,
      ),
      enableInteraction: false,
    );
    await map.addGeoJsonSource(_selected, _collection([?widget.selected]));
    await map.addSymbolLayer(
      _selected,
      _selected,
      const SymbolLayerProperties(
        iconImage: _pin,
        iconAnchor: 'bottom',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      enableInteraction: false,
    );
    if (!mounted) return;
    _styleReady = true;
    // The widget may have changed while the layers were being added.
    await _updateRoutes();
    await _updateVehicle();
    await _updateResults();
    await _updateSelected();
  }

  Future<void> _addRouteLayers(MapLibreMapController map) async {
    await map.addImage(_chevron, await _drawChevron(), false, 3);
    await map.addImage(_vehicle, await _drawVehicle(), false, 3);
    // Below the road names, which then stay readable on the route.
    Future<void> line(String id, String edge, String color, double width) =>
        map.addLineLayer(
          id.replaceAll('-edge', ''),
          id,
          LineLayerProperties(
            lineColor: id.endsWith('-edge') ? edge : color,
            lineWidth: id.endsWith('-edge') ? width + 3 : width,
            lineCap: 'round',
            lineJoin: 'round',
          ),
          belowLayerId: 'road-name',
          enableInteraction: false,
        );
    for (final (source, edge, color, width) in [
      (_otherRoutes, '#7f9fd6', '#a9c3f0', 7.0),
      (_route, '#0f4fc4', '#2f7bff', 10.0),
      (_passed, '#8b93a0', '#a9b0bb', 10.0),
    ]) {
      await map.addGeoJsonSource(source, _lines(const []));
      await line('$source-edge', edge, color, width);
      await line(source, edge, color, width);
    }
    await map.addSymbolLayer(
      _route,
      _chevron,
      const SymbolLayerProperties(
        iconImage: _chevron,
        symbolPlacement: 'line',
        symbolSpacing: 70,
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
        iconRotationAlignment: 'map',
      ),
      belowLayerId: 'road-name',
      enableInteraction: false,
    );
    await map.addGeoJsonSource(_vehicle, _collection(const []));
    await map.addSymbolLayer(
      _vehicle,
      _vehicle,
      const SymbolLayerProperties(
        iconImage: _vehicle,
        iconRotate: ['get', 'bearing'],
        iconRotationAlignment: 'map',
        iconPitchAlignment: 'map',
        iconAllowOverlap: true,
        iconIgnorePlacement: true,
      ),
      enableInteraction: false,
    );
  }

  Future<void> _updateRoutes() async {
    final map = _map;
    if (map == null) return;
    final chosen = widget.routes.elementAtOrNull(widget.selectedRoute);
    final done = widget.travelled;
    await map.setGeoJsonSource(
      _otherRoutes,
      _lines([
        for (final route in widget.routes)
          if (!identical(route, chosen)) route.points,
      ]),
    );
    await map.setGeoJsonSource(
      _route,
      _lines([
        if (chosen != null)
          done == null
              ? chosen.points
              : [done.point, ...chosen.points.skip(done.segment + 1)],
      ]),
    );
    await map.setGeoJsonSource(
      _passed,
      _lines([
        if (chosen != null && done != null)
          [...chosen.points.take(done.segment + 1), done.point],
      ]),
    );
  }

  Future<void> _updateVehicle() async {
    final vehicle = widget.vehicle;
    await _map?.setGeoJsonSource(_vehicle, {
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
  }

  static Map<String, dynamic> _lines(List<List<GeoPoint>> lines) => {
    'type': 'FeatureCollection',
    'features': [
      for (final line in lines)
        if (line.length > 1)
          {
            'type': 'Feature',
            'geometry': {
              'type': 'LineString',
              'coordinates': [
                for (final p in line) [p.longitude, p.latitude],
              ],
            },
            'properties': <String, dynamic>{},
          },
    ],
  };

  Future<void> _updateResults() async =>
      _map?.setGeoJsonSource(_results, _collection(widget.results));

  Future<void> _updateSelected() async =>
      _map?.setGeoJsonSource(_selected, _collection([?widget.selected]));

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

  Future<void> _onTap(Point<double> point, LatLng at) async {
    final map = _map;
    if (map == null || !_styleReady) return;
    // A finger covers more than a point, so look in a square around it. The
    // native map measures the screen in physical pixels, the web one doesn't.
    final reach = 18.0 * (kIsWeb ? 1 : MediaQuery.devicePixelRatioOf(context));
    final area = Rect.fromCenter(
      center: Offset(point.x, point.y),
      width: reach * 2,
      height: reach * 2,
    );
    final result = _nearest(
      await map.queryRenderedFeaturesInRect(area, [_results], null),
      at,
    );
    if (!mounted) return;
    final id = (result?['properties'] as Map?)?['place'];
    final known = widget.results.where((p) => p.id == id).firstOrNull;
    if (known != null) return widget.onPlaceTap(known);

    if (!widget.showPlaces) return widget.onEmptyTap();
    final poi = _nearest(
      await map.queryRenderedFeaturesInRect(area, [poiLayerId], null),
      at,
    );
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

  static Map<dynamic, dynamic>? _nearest(List<dynamic> features, LatLng at) {
    double distance(Object? f) {
      final p = _pointOf(f)!;
      return pow(p[0] - at.longitude, 2) + pow(p[1] - at.latitude, 2) * 1.0;
    }

    final points = features.where((f) => _pointOf(f) != null).toList();
    if (points.isEmpty) return null;
    return points.reduce((a, b) => distance(a) <= distance(b) ? a : b) as Map;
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
  Widget build(BuildContext context) => MapLibreMap(
    styleString: widget.style,
    initialCameraPosition: _camera,
    trackCameraPosition: true,
    onCameraMove: (position) => _camera = position,
    onMapCreated: (map) => _map = map,
    onCameraMoveStarted: (reason) {
      if (reason == CameraMoveReason.gesture) widget.onGesture();
    },
    onStyleLoadedCallback: _onStyleLoaded,
    myLocationEnabled: widget.showLocation,
    myLocationRenderMode: widget.showLocation
        ? MyLocationRenderMode.compass
        : MyLocationRenderMode.normal,
    onUserLocationUpdated: (location) => widget.onLocation(
      location.position.latitude,
      location.position.longitude,
    ),
    compassEnabled: widget.showCompass,
    compassViewPosition: CompassViewPosition.topLeft,
    compassViewMargins: const Point(16, 60),
    // The credit is shown by the home screen, where the panel can't cover it.
    attributionEnabled: false,
    onMapClick: _onTap,
    onMapLongClick: (_, at) => widget.onLongPress(at.latitude, at.longitude),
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
