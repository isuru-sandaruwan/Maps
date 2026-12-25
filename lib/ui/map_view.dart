import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../map_style.dart';
import '../models/place.dart';
import '../models/trip_route.dart';
import '../vehicle_icon.dart';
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
    this.turnStep,
    this.detailed = false,
    this.vehicleIcon = VehicleIcon.arrow,
    this.vehicleColor = VehicleColor.white,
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

  /// The 3D+ view: a wider route, traffic lights on it and an arrow on the
  /// next turn. It comes with a style of its own.
  final bool detailed;

  /// The step of the selected route whose turn gets a white arrow.
  final int? turnStep;

  /// What stands for the person while the map isn't following them.
  final VehicleIcon vehicleIcon;
  final VehicleColor vehicleColor;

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
  static const _vehicle = 'vehicle', _signs = 'signs';
  static const _turn = 'turn', _turnHead = 'turn-head';
  static const _turnClear = 'turn-clear';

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

  Future<void> setPitch(double pitch) async {
    await _map?.easeTo(mb.CameraOptions(pitch: pitch), _over(300));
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
    } else if (oldWidget.turnStep != widget.turnStep) {
      unawaited(_updateTurn());
    }
    if (oldWidget.vehicleIcon != widget.vehicleIcon ||
        oldWidget.vehicleColor != widget.vehicleColor) {
      final vehicle = _shownVehicle;
      if (vehicle != null) unawaited(showVehicle(vehicle));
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
      await image(_turnHead, await _drawTurnHead());
      await image(_turnClear, await _draw(54, 54, (_) {}));
      _vehicleImages = {VehicleIcon.arrow.name};
      await image(VehicleIcon.arrow.name, await _drawVehicle());
      for (final kind in SignKind.values) {
        await image(kind.name, await _drawSign(kind));
      }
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
              // Close by, the route covers most of a lane.
              'line-width': !widget.detailed
                  ? edge
                        ? width + 3
                        : width
                  : [
                      'interpolate', ['linear'], ['zoom'], //
                      15, edge ? width + 3 : width,
                      18, edge ? width * 1.6 + 4 : width * 1.6,
                    ],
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
      // The arrow of the next turn goes over the road names. Empty icons along
      // it take the place of names that would run into it.
      await source(_turnClear);
      await layer({
        'id': _turnClear,
        'type': 'symbol',
        'source': _turnClear,
        'minzoom': 15,
        'layout': {'icon-image': _turnClear, 'icon-allow-overlap': true},
      });
      await source(_turn);
      for (final edge in [true, false]) {
        await layer({
          'id': edge ? '$_turn-edge' : _turn,
          'type': 'line',
          'source': _turn,
          'minzoom': 15,
          'layout': {'line-cap': 'butt', 'line-join': 'round'},
          'paint': {
            'line-color': edge ? '#15246b' : '#ffffff',
            'line-width': edge ? 17 : 12,
          },
        });
      }
      await source(_turnHead);
      await layer({
        'id': _turnHead,
        'type': 'symbol',
        'source': _turnHead,
        'minzoom': 15,
        'layout': {
          'icon-image': _turnHead,
          'icon-rotate': ['get', 'bearing'],
          'icon-rotation-alignment': 'map',
          'icon-pitch-alignment': 'map',
          ...onTop,
        },
      });
      await source(_signs);
      await layer({
        'id': _signs,
        'type': 'symbol',
        'source': _signs,
        'minzoom': 14.5,
        'layout': {
          'icon-image': ['get', 'icon'],
          'icon-anchor': 'bottom',
          'icon-size': [
            'interpolate', ['linear'], ['zoom'], 14.5, 0.55, 17, 1, //
          ],
          ...onTop,
        },
      });
      await source(_vehicle);
      await layer({
        'id': _vehicle,
        'type': 'symbol',
        'source': _vehicle,
        'layout': {
          'icon-image': ['get', 'icon'],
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
    await _setData(_signs, {
      'type': 'FeatureCollection',
      'features': [
        if (chosen != null && widget.detailed)
          for (final sign in chosen.signs)
            _spot(chosen.pointAt(sign.at), {'icon': sign.kind.name}),
      ],
    });
    await _updateTurn();
  }

  /// A white arrow along the selected route, around its next turn.
  Future<void> _updateTurn() async {
    final route = widget.routes.elementAtOrNull(widget.selectedRoute);
    final step = widget.turnStep;
    final line = route == null || step == null || !widget.detailed
        ? const <GeoPoint>[]
        : route.turnLine(step);
    const look = (color: '#ffffff', edge: '#15246b');
    await _setData(_turn, _lines([(line, look)]));
    await _setData(_turnClear, {
      'type': 'FeatureCollection',
      'features': [
        if (line.length > 1)
          for (final p in evenPoints(line, 4)) _spot(p, const {}),
      ],
    });
    await _setData(_turnHead, {
      'type': 'FeatureCollection',
      'features': [
        if (line.length > 1)
          _spot(line.last, {
            'bearing': bearingBetween(line[line.length - 2], line.last),
          }),
      ],
    });
  }

  static Map<String, dynamic> _spot(
    GeoPoint at,
    Map<String, dynamic> properties,
  ) => {
    'type': 'Feature',
    'geometry': {
      'type': 'Point',
      'coordinates': [at.longitude, at.latitude],
    },
    'properties': properties,
  };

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

  /// Names of the pictures of vehicles that the style has by now.
  Set<String> _vehicleImages = {};

  /// Gives the style the picture of the chosen vehicle, and tells its name.
  Future<String> _vehicleImage() async {
    final icon = widget.vehicleIcon, color = widget.vehicleColor;
    if (!icon.isPicture) return icon.name;
    final name = '${icon.name}-${color.name}';
    if (_vehicleImages.contains(name)) return name;
    try {
      final file = await rootBundle.load(
        icon.picture(VehicleSide.above, color),
      );
      final codec = await ui.instantiateImageCodec(file.buffer.asUint8List());
      final picture = (await codec.getNextFrame()).image;
      final png = await picture.toByteData(format: ui.ImageByteFormat.png);
      await _map?.addImage(
        name,
        picture.width / icon.size,
        mb.StyleImage.bytes(png!.buffer.asUint8List()),
      );
      picture.dispose();
      codec.dispose();
      _vehicleImages.add(name);
      return name;
    } on Exception catch (e) {
      debugPrint('The picture $name was not set: $e');
      return VehicleIcon.arrow.name;
    }
  }

  /// Shows the arrow on the map, for while the camera isn't following it.
  Future<void> showVehicle(({GeoPoint point, double bearing})? vehicle) async {
    if (vehicle == null && _shownVehicle == null) return;
    // Skips pictures that come faster than the map can take them.
    if (_placingVehicle && vehicle != null) return;
    _shownVehicle = vehicle;
    if (!_styleReady) return;
    _placingVehicle = true;
    final image = vehicle == null ? null : await _vehicleImage();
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
            'properties': {'bearing': vehicle.bearing, 'icon': image},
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

  /// The head of the arrow that shows the next turn, pointing up. Its foot is
  /// in the middle, where the line ends.
  static Future<Uint8List> _drawTurnHead() => _draw(150, 150, (canvas) {
    final head = Path()
      ..moveTo(75, 10)
      ..lineTo(135, 80)
      ..lineTo(15, 80)
      ..close();
    canvas
      ..drawPath(
        head,
        Paint()
          ..color = const Color(0xFF15246B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 15
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(head, Paint()..color = Colors.white)
      // Joins the head and the line without an edge between them.
      ..drawRect(
        const Rect.fromLTWH(57, 70, 36, 24),
        Paint()..color = Colors.white,
      );
  });

  static Future<Uint8List> _drawSign(SignKind kind) =>
      _draw(96, 144, (canvas) => paintSign(canvas, kind));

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

/// A traffic light or a railway crossing, 96 wide and 144 high.
void paintSign(Canvas canvas, SignKind kind) {
  final white = Paint()..color = Colors.white;
  final black = Paint()..color = const Color(0xFF22252B);
  switch (kind) {
    case SignKind.trafficLight:
      canvas
        ..drawRRect(
          RRect.fromLTRBR(20, 6, 76, 138, const Radius.circular(28)),
          white,
        )
        ..drawRRect(
          RRect.fromLTRBR(27, 13, 69, 131, const Radius.circular(21)),
          black,
        );
      for (final (i, color) in const [
        Color(0xFFF2453A),
        Color(0xFFF9C22E),
        Color(0xFF26B765),
      ].indexed) {
        canvas.drawCircle(Offset(48, 36 + i * 36), 14, Paint()..color = color);
      }
    case SignKind.railwayCrossing:
      canvas
        ..drawCircle(const Offset(48, 90), 44, white)
        ..drawCircle(const Offset(48, 90), 37, black);
      final cross = Paint()
        ..color = const Color(0xFFF9C22E)
        ..strokeWidth = 11
        ..strokeCap = StrokeCap.round;
      canvas
        ..drawLine(const Offset(28, 70), const Offset(68, 110), cross)
        ..drawLine(const Offset(68, 70), const Offset(28, 110), cross);
  }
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
