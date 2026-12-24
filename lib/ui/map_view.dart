import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../map_style.dart';
import '../models/place.dart';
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

  @override
  State<MapView> createState() => MapViewState();
}

class MapViewState extends State<MapView> {
  static const _results = 'results', _selected = 'selected', _pin = 'pin';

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

  Future<void> setTilted(bool tilted) async {
    await _map?.animateCamera(CameraUpdate.tiltTo(tilted ? 55 : 0));
  }

  /// Zooms so that all [places] fit in the part of the map above the panel.
  Future<void> fit(List<Place> places, double panelHeight) async {
    if (places.isEmpty) return;
    if (places.length == 1) {
      return moveTo(places.first.latitude, places.first.longitude);
    }
    final lats = places.map((p) => p.latitude);
    final lons = places.map((p) => p.longitude);
    await _map?.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(lats.reduce(min), lons.reduce(min)),
          northeast: LatLng(lats.reduce(max), lons.reduce(max)),
        ),
        left: 48,
        right: 48,
        top: 90,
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
    if (oldWidget.selected?.id != widget.selected?.id) {
      unawaited(_updateSelected());
    }
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null || !mounted) return;
    await map.addImage(_pin, await _drawPin(), false, 3);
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
    await _updateResults();
    await _updateSelected();
  }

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

  static Future<Uint8List> _drawPin() async {
    const width = 108.0, height = 138.0, centre = Offset(54, 52);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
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
    final image = await recorder.endRecording().toImage(
      width.toInt(),
      height.toInt(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) => MapLibreMap(
    styleString: widget.style,
    initialCameraPosition: _camera,
    trackCameraPosition: true,
    onCameraMove: (position) => _camera = position,
    onMapCreated: (map) => _map = map,
    onStyleLoadedCallback: _onStyleLoaded,
    myLocationEnabled: widget.showLocation,
    myLocationRenderMode: widget.showLocation
        ? MyLocationRenderMode.compass
        : MyLocationRenderMode.normal,
    onUserLocationUpdated: (location) => widget.onLocation(
      location.position.latitude,
      location.position.longitude,
    ),
    compassViewPosition: CompassViewPosition.topLeft,
    compassViewMargins: const Point(16, 60),
    // The credit is shown by the home screen, where the panel can't cover it.
    attributionEnabled: false,
    onMapClick: _onTap,
    onMapLongClick: (_, at) => widget.onLongPress(at.latitude, at.longitude),
  );
}
