import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../map_style.dart';
import '../models/category.dart';
import '../models/place.dart';
import '../models/trip_route.dart';
import '../services/library.dart';
import '../services/navigation_session.dart';
import '../services/place_service.dart';
import '../services/route_service.dart';
import '../services/route_tracker.dart';
import '../services/trip_planner.dart';
import '../trip_view.dart';
import 'map_view.dart';
import 'me_page.dart';
import 'navigation_view.dart';
import 'place_details.dart';
import 'routes_page.dart';
import 'search_screen.dart';
import 'theme.dart';
import 'vehicle_marker.dart';
import 'vehicle_sheet.dart';
import 'widgets.dart';

enum _Tab { explore, routes, me }

/// The map with a draggable panel and the three tabs over it.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.library,
    required this.places,
    required this.routes,
    required this.fixes,
    this.speaker,
    this.showMap = true,
  });

  final Library library;
  final PlaceService places;
  final RouteService routes;
  final Stream<Fix> Function() fixes;
  final Speaker? speaker;
  final bool showMap;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  static const _low = 0.2, _middle = 0.4, _routes = 0.5, _high = 0.88;

  final _map = GlobalKey<MapViewState>();
  final _sheet = DraggableScrollableController();
  final _sheetSize = ValueNotifier<double>(_middle);

  _Tab _tab = _Tab.explore;
  Place? _selected;
  bool _loadingDetails = false;
  int _request = 0;

  PlaceCategory? _category;
  List<Place> _results = const [];
  bool _loadingResults = false;
  String? _resultsError;

  bool _showLocation = false;
  bool _tilted = false;
  GeoPoint? _me;
  StreamSubscription<Position>? _positions;

  late final _planner = TripPlanner(widget.routes, locate: _locate)
    ..addListener(_onPlan);
  late final Speaker _speaker = widget.speaker ?? PhoneSpeaker();
  List<TripRoute> _shownRoutes = const [];
  NavigationSession? _trip;
  bool _following = true;

  /// The whole route is on the screen, flat, until the map moves on.
  bool _overview = false;

  /// Moves the map and the vehicle for every picture of the screen.
  late final Ticker _ticker = createTicker((_) => _onFrame());
  VehicleView? _view;
  DateTime? _viewAt;
  DateTime _flyingUntil = DateTime(0);
  DateTime _greyAt = DateTime(0);

  GeoPoint get _centre =>
      _map.currentState?.centre ??
      (latitude: Config.startLatitude, longitude: Config.startLongitude);

  @override
  void initState() {
    super.initState();
    if (widget.showMap) unawaited(_showLocationIfAllowed());
  }

  @override
  void dispose() {
    _ticker.dispose();
    unawaited(_positions?.cancel());
    _trip?.dispose();
    _planner.dispose();
    _sheet.dispose();
    _sheetSize.dispose();
    super.dispose();
  }

  // Location ----------------------------------------------------------------

  /// Shows the blue dot at start only if permission was given before, so the
  /// app doesn't open with a permission question.
  Future<void> _showLocationIfAllowed() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        await _goToMe();
      }
    } on Exception {
      // The location button reports problems when it is pressed.
    }
  }

  Future<void> _goToMe() async {
    final me = await _locate();
    if (me != null) {
      await _map.currentState?.moveTo(me.latitude, me.longitude, zoom: 16);
    }
  }

  /// Where the phone is. Returns null after saying why it isn't known.
  Future<GeoPoint?> _locate() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        _say(
          'Location is off for this app.',
          action: SnackBarAction(
            label: 'Settings',
            onPressed: Geolocator.openAppSettings,
          ),
        );
        return null;
      }
      if (permission == LocationPermission.denied) {
        _say('Allow location to see where you are on the map.');
        return null;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        _say(
          'Location is turned off on this phone.',
          action: SnackBarAction(
            label: 'Turn on',
            onPressed: Geolocator.openLocationSettings,
          ),
        );
        return null;
      }
      if (!mounted) return null;
      setState(() => _showLocation = true);
      final position =
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              timeLimit: Duration(seconds: 15),
            ),
          ).catchError(
            (Object _) => Geolocator.getLastKnownPosition().then((p) => p!),
          );
      final me = (latitude: position.latitude, longitude: position.longitude);
      if (mounted) setState(() => _me = me);
      if (mounted) _watchMe();
      return me;
    } on Object {
      _say('Your location could not be found. Try again outdoors.');
      return null;
    }
  }

  /// Keeps the distances to places right on the move. A trip has its own,
  /// faster positions, and the phone gives only one of the two at a time.
  void _watchMe() {
    if (_trip != null) return;
    _positions ??=
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(distanceFilter: 25),
        ).listen(
          (p) => _me = (latitude: p.latitude, longitude: p.longitude),
          onError: (_) {},
        );
  }

  void _say(String text, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), action: action, persist: false),
      );
  }

  // Places ------------------------------------------------------------------

  void _setSheet(double size) {
    if (_sheet.isAttached) {
      _sheet.animateTo(
        size,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _openPlace(Place place, {bool move = true}) async {
    final request = ++_request;
    widget.library.addRecent(place);
    setState(() {
      _selected = place;
      _loadingDetails = true;
    });
    _setSheet(_middle);
    if (move) {
      unawaited(_map.currentState?.moveTo(place.latitude, place.longitude));
    }
    var detailed = place;
    try {
      if (place.address.isEmpty) {
        final near = await widget.places.reverse(
          place.latitude,
          place.longitude,
        );
        if (near != null) detailed = _withAddress(place, near);
      }
      detailed = await widget.places.details(detailed);
    } on PlaceServiceException {
      // What is already known about the place still shows.
    }
    if (!mounted || request != _request) return;
    setState(() {
      _selected = detailed;
      _loadingDetails = false;
    });
  }

  /// [place] with the address of the thing mapped nearest to it. When that
  /// thing is the place itself, its details can be looked up as well.
  static Place _withAddress(Place place, Place near) {
    if (near.name.toLowerCase() == place.name.toLowerCase()) {
      return place.withDetailsFrom(near);
    }
    return Place(
      name: place.name,
      latitude: place.latitude,
      longitude: place.longitude,
      kind: place.kind,
      address: near.address.isEmpty ? near.name : near.address,
      osmType: place.osmType,
      osmId: place.osmId,
    );
  }

  void _dropPin(double latitude, double longitude) => unawaited(
    _openPlace(
      Place(name: 'Dropped pin', latitude: latitude, longitude: longitude),
      move: false,
    ),
  );

  void _closePlace() {
    _request++;
    setState(() => _selected = null);
  }

  Future<void> _openCategory(PlaceCategory category) async {
    final request = ++_request;
    setState(() {
      _tab = _Tab.explore;
      _selected = null;
      _category = category;
      _results = const [];
      _resultsError = null;
      _loadingResults = true;
    });
    _setSheet(_middle);
    List<Place> results = const [];
    String? error;
    try {
      final centre = _centre;
      results = await widget.places.nearby(
        category,
        centre.latitude,
        centre.longitude,
      );
    } on PlaceServiceException catch (e) {
      error = e.message;
    }
    // Opening one place must not lose the list that was still loading.
    if (!mounted || _category != category) return;
    setState(() {
      _results = results;
      _resultsError = error;
      _loadingResults = false;
    });
    if (request == _request) {
      final height = MediaQuery.sizeOf(context).height * _middle;
      unawaited(_map.currentState?.fit(results.take(15).toList(), height));
    }
  }

  void _closeCategory() => setState(() {
    _category = null;
    _results = const [];
  });

  Future<Object?> _pushSearch({String? hint, bool placesOnly = false}) {
    final centre = _centre;
    return Navigator.of(context).push<Object>(
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          library: widget.library,
          places: widget.places,
          latitude: centre.latitude,
          longitude: centre.longitude,
          from: _me,
          hint: hint ?? 'Search places and addresses',
          placesOnly: placesOnly,
        ),
      ),
    );
  }

  Future<void> _search() async {
    final choice = await _pushSearch();
    if (!mounted) return;
    if (choice is Place) {
      _closeCategory();
      setState(() => _tab = _Tab.explore);
      await _openPlace(choice);
    } else if (choice is PlaceCategory) {
      await _openCategory(choice);
    }
  }

  Future<void> _choosePlace(String hint, ValueChanged<Place> set) async {
    final choice = await _pushSearch(hint: hint, placesOnly: true);
    if (choice is Place) set(choice);
  }

  void _chooseFor(String label, ValueChanged<Place> set) =>
      unawaited(_choosePlace('Search for your $label address', set));

  // Trips -------------------------------------------------------------------

  void _navigateTo(Place place) {
    _setTab(_Tab.routes);
    _planner.clear();
    unawaited(_planner.plan(to: place));
  }

  /// Shows newly found routes on the map.
  void _onPlan() {
    if (!mounted) return;
    setState(() {});
    if (identical(_planner.routes, _shownRoutes)) return;
    _shownRoutes = _planner.routes;
    if (_shownRoutes.isEmpty) return;
    _setSheet(_routes);
    final height = MediaQuery.sizeOf(context).height * _routes;
    unawaited(
      _map.currentState?.fitPoints([
        for (final route in _shownRoutes) ...route.points,
      ], height),
    );
  }

  /// The part of the map above the arrow, as a share of its height.
  static const _arrowAt = 0.62;

  void _startTrip() {
    final route = _planner.route, to = _planner.destination;
    if (route == null || to == null || _trip != null) return;
    // First, or the trip would get the slow positions meant for the map.
    unawaited(_positions?.cancel());
    _positions = null;
    final trip = NavigationSession(
      route: route,
      destination: to,
      stops: _planner.stops,
      mode: _planner.mode,
      avoidTolls: _planner.avoidTolls,
      avoidHighways: _planner.avoidHighways,
      service: widget.routes,
      speaker: _speaker,
      fixes: widget.fixes(),
    )..addListener(_onTrip);
    setState(() {
      _trip = trip;
      _following = true;
      _overview = false;
    });
    if (widget.showMap) {
      unawaited(_keepScreenOn(true));
      _view = null;
      _flyBehind();
      unawaited(_ticker.start());
    }
  }

  Future<void> _keepScreenOn(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } on Object catch (e) {
      debugPrint('Screen may turn off: $e'); // Navigation still works.
    }
  }

  void _onTrip() {
    if (!mounted || _trip == null) return;
    setState(() {});
  }

  static double _pitch(TripView view) => switch (view) {
    TripView.flat => 0,
    TripView.tilted => 55,
    TripView.detailed => 60,
  };

  /// How the map should look now, seen from behind the vehicle.
  VehicleView? _viewAim(DateTime now) {
    final trip = _trip;
    if (trip == null) return null;
    final points = trip.route.points, progress = trip.progress;
    final vehicle =
        trip.motion.at(now) ??
        (point: points[0], bearing: bearingBetween(points[0], points[1]));
    final toStep = progress?.toStep ?? double.infinity;
    // Further away when driving fast, and close to a turn.
    final slow = !trip.mode.isMotor || toStep < 150;
    final fast = ((trip.speed - 8) / 17).clamp(0.0, 1.0);
    final view = widget.library.tripView;
    final zoom = view == TripView.detailed
        ? (slow ? 18.2 : 17.8 - 1.6 * fast)
        : (slow ? 17.5 : 17 - 1.5 * fast);
    return (
      point: vehicle.point,
      bearing: vehicle.bearing,
      zoom: zoom,
      pitch: _pitch(view),
      // The arrow stands low on the screen, to show more of the road ahead.
      top: MediaQuery.sizeOf(context).height * (2 * _arrowAt - 1),
    );
  }

  void _flyBehind() {
    const milliseconds = 500;
    final now = DateTime.now();
    final aim = _viewAim(now), map = _map.currentState;
    if (aim == null || map == null) return;
    _view = aim;
    _viewAt = now;
    _flyingUntil = now.add(const Duration(milliseconds: milliseconds));
    unawaited(map.flyBehind(aim, milliseconds));
  }

  void _onFrame() {
    final trip = _trip, map = _map.currentState;
    if (trip == null || map == null) return;
    final now = DateTime.now();
    if (_following) {
      final aim = _viewAim(now)!;
      final before = _view ?? aim;
      final passed =
          now.difference(_viewAt ?? now).inMicroseconds /
          Duration.microsecondsPerSecond;
      double ease(double from, double to, double seconds) =>
          from + (to - from) * (1 - exp(-passed / seconds));
      _view = (
        point: aim.point,
        bearing: aim.bearing,
        zoom: ease(before.zoom, aim.zoom, 0.8),
        pitch: ease(before.pitch, aim.pitch, 0.25),
        top: aim.top,
      );
      _viewAt = now;
      if (now.isAfter(_flyingUntil)) unawaited(map.follow(_view!));
      unawaited(map.showVehicle(null));
    } else {
      unawaited(map.showVehicle(trip.motion.at(now)));
    }
    if (now.difference(_greyAt).inMilliseconds > 200) {
      _greyAt = now;
      if (trip.motion.along case final along?) {
        unawaited(map.showTravelled(along));
      }
    }
  }

  void _setFollowing(bool following) {
    if (_trip == null || _following == following) return;
    setState(() {
      _following = following;
      if (following) _overview = false;
    });
    if (following) _flyBehind();
  }

  /// The stops of the trip, to add or leave out one on the way.
  void _showStops(NavigationSession trip) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => TripStops(
      session: trip,
      onAdd: () async {
        Navigator.pop(context);
        await _choosePlace('Add a stop', (place) async {
          widget.library.addRecent(place);
          _tellChange(trip, await trip.addStop(place));
        });
      },
      onRemove: (place) async {
        Navigator.pop(context);
        _tellChange(trip, await trip.removeStop(place));
      },
    ),
  );

  void _chooseIcon(NavigationSession trip) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.9,
    ),
    builder: (context) => VehicleSheet(
      icon: widget.library.vehicleIcon(trip.mode),
      color: widget.library.vehicleColor(trip.mode),
      onDone: (icon, color) =>
          widget.library.setVehicle(trip.mode, icon, color),
    ),
  );

  void _tellChange(NavigationSession trip, bool done) {
    if (_trip != trip || done) return;
    _say(trip.rerouteError ?? 'The stops could not be changed. Try again.');
  }

  Future<void> _showWholeRoute() async {
    final trip = _trip, map = _map.currentState;
    if (trip == null) return;
    setState(() {
      _following = false;
      _overview = true;
    });
    await map?.fitPoints(
      trip.route.points.skip(trip.progress?.segment ?? 0).toList(),
      NavigationView.panelHeight,
      top: 210,
      side: 90, // Clear of the speed and the buttons.
    );
  }

  Future<void> _endTrip() async {
    final trip = _trip;
    if (trip == null) return;
    final arrived = trip.arrived;
    final at = trip.progress?.point;
    setState(() {
      _trip = null;
      _tilted = false;
      if (at != null) _me = at;
    });
    trip.dispose();
    _ticker.stop();
    unawaited(_map.currentState?.showVehicle(null));
    if (widget.showMap) unawaited(_keepScreenOn(false));
    if (_showLocation) _watchMe();
    if (arrived) {
      _planner.clear();
      _setTab(_Tab.explore);
    }
    final map = _map.currentState;
    await map?.flatten();
  }

  /// The Back button is easy to press by accident while driving, so ask.
  Future<void> _confirmEndTrip() async {
    if (_trip?.arrived ?? true) return _endTrip();
    final end = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End navigation?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep going'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End'),
          ),
        ],
      ),
    );
    if (end ?? false) await _endTrip();
  }

  void _setTab(_Tab tab) {
    _request++;
    setState(() {
      _tab = tab;
      _selected = null;
    });
    _setSheet(_middle);
  }

  void _back() {
    if (_trip != null) {
      unawaited(_confirmEndTrip());
    } else if (_selected != null) {
      _closePlace();
    } else if (_tab != _Tab.explore) {
      _setTab(_Tab.explore);
    } else {
      _closeCategory();
    }
  }

  // Layout ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final night = Theme.of(context).brightness == Brightness.dark;
    final library = widget.library;
    final trip = _trip;
    final planning = _tab == _Tab.routes && _selected == null;
    final detailed = trip != null && library.tripView == TripView.detailed;
    final mode = trip?.mode ?? _planner.mode;
    final icon = library.vehicleIcon(mode);
    final iconColor = library.vehicleColor(mode);
    return PopScope(
      canPop:
          _trip == null &&
          _selected == null &&
          _category == null &&
          _tab == _Tab.explore,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        bottomNavigationBar: trip == null ? _tabs() : null,
        body: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Positioned.fill(
                child: widget.showMap
                    ? MapView(
                        key: _map,
                        style: _style(night, detailed),
                        showPlaces: library.showPlaces,
                        showLocation: _showLocation && trip == null,
                        results: trip == null && !planning
                            ? _results
                            : const [],
                        resultColor: _category?.color ?? accentBlue,
                        selected:
                            trip?.destination ??
                            (planning ? _planner.destination : _selected),
                        routes: trip != null
                            ? _tripRoutes(trip)
                            : planning
                            ? _planner.routes
                            : const [],
                        selectedRoute: trip == null ? _planner.selected : 0,
                        stops:
                            trip?.stops ??
                            (planning ? _planner.stops : const []),
                        onRouteTap: trip != null
                            ? (_) => trip.takeOffer()
                            : planning
                            ? _planner.select
                            : null,
                        turnStep: trip == null || trip.arrived
                            ? null
                            : trip.progress?.step ?? 1,
                        vehicleIcon: icon,
                        vehicleColor: iconColor,
                        detailed: detailed,
                        showCompass: trip == null,
                        creditBottom: trip == null
                            ? _middle * box.maxHeight + 36
                            : NavigationView.panelHeight +
                                  MediaQuery.paddingOf(context).bottom +
                                  30,
                        onGesture: () => _setFollowing(false),
                        onPlaceTap: (place) {
                          if (_trip == null) _openPlace(place);
                        },
                        onEmptyTap: () {
                          if (_trip == null && _selected != null) _closePlace();
                        },
                        onLongPress: (latitude, longitude) {
                          if (_trip == null) _dropPin(latitude, longitude);
                        },
                      )
                    : const SizedBox(),
              ),
              if (trip != null && _following) ...[
                if (detailed)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: box.maxHeight * _arrowAt + 38,
                    child: Center(
                      child: switch (trip.road) {
                        final road? when !trip.arrived && trip.offer == null =>
                          RoadPill(road),
                        _ => const SizedBox(),
                      },
                    ),
                  ),
                Positioned(
                  left: box.maxWidth / 2 - icon.size / 2,
                  top: box.maxHeight * _arrowAt - icon.size / 2,
                  child: IgnorePointer(
                    child: VehicleMarker(
                      icon: icon,
                      color: iconColor,
                      fromBehind: library.tripView != TripView.flat,
                    ),
                  ),
                ),
              ],
              if (trip != null) ...[
                Positioned.fill(
                  child: NavigationView(
                    session: trip,
                    following: _following,
                    nextView: _overview
                        ? library.tripView
                        : library.tripView.next,
                    onFollow: () => _setFollowing(true),
                    onOverview: _showWholeRoute,
                    onView: () {
                      if (!_overview) library.tripView = library.tripView.next;
                      setState(() => _overview = false);
                      // While following, the next pictures tilt the map.
                      if (!_following) {
                        _map.currentState?.setPitch(_pitch(library.tripView));
                      }
                    },
                    onLayers: _showLayers,
                    satellite: library.satellite,
                    onExit: _endTrip,
                    onStops: () => _showStops(trip),
                  ),
                ),
                // Above the rest, but smaller than the picture with its glow.
                if (_following)
                  Positioned(
                    left: box.maxWidth / 2 - 42,
                    top: box.maxHeight * _arrowAt - 50,
                    width: 84,
                    height: 92,
                    child: Tooltip(
                      message: 'Change this icon',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _chooseIcon(trip),
                      ),
                    ),
                  ),
              ] else ...[
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 12,
                  right: 14,
                  child: Column(
                    children: [
                      MapButton(
                        icon: Icons.layers_outlined,
                        tooltip: 'Map layers',
                        onPressed: _showLayers,
                      ),
                      const SizedBox(height: 10),
                      MapButton(
                        icon: Icons.traffic,
                        tooltip: library.showTraffic
                            ? 'Hide live traffic'
                            : 'Show live traffic',
                        active: library.showTraffic,
                        onPressed: () =>
                            library.showTraffic = !library.showTraffic,
                      ),
                    ],
                  ),
                ),
                _aboveSheet(box.maxHeight),
                NotificationListener<DraggableScrollableNotification>(
                  onNotification: (n) {
                    _sheetSize.value = n.extent;
                    return false;
                  },
                  child: DraggableScrollableSheet(
                    controller: _sheet,
                    initialChildSize: _middle,
                    minChildSize: _low,
                    maxChildSize: _high,
                    snap: true,
                    snapSizes: const [_middle, _routes],
                    builder: _panel,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Making the style takes a moment, and it hardly ever changes.
  final _styles = <(bool, bool, bool, bool, bool, MapPalette, bool), String>{};
  String _style(bool night, bool detailed) {
    final library = widget.library;
    final look = (
      night,
      library.buildings3d,
      library.showPlaces,
      library.showTraffic,
      library.satellite,
      !night && library.naturalColors
          ? MapPalette.natural
          : library.colorTheme.map(night: night),
      detailed,
    );
    return _styles[look] ??= buildMapStyle(
      night: night,
      buildings3d: look.$2,
      showPlaces: look.$3,
      showTraffic: look.$4,
      satellite: look.$5,
      palette: look.$6,
      detailed: detailed,
    );
  }

  // The map redraws its routes only when it gets another list.
  List<TripRoute> _drawn = const [];
  List<TripRoute> _tripRoutes(NavigationSession trip) =>
      identical(_drawn.firstOrNull, trip.route) &&
          identical(_drawn.elementAtOrNull(1), trip.offer?.route)
      ? _drawn
      : _drawn = [trip.route, ?trip.offer?.route];

  /// The location and 3D buttons and the data credit, which ride on top of
  /// the panel until it covers most of the map.
  Widget _aboveSheet(double height) => ValueListenableBuilder(
    valueListenable: _sheetSize,
    builder: (context, size, child) => Positioned(
      left: 14,
      right: 14,
      bottom: min(size, 0.6) * height + 12,
      child: child!,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: MapCredit(satellite: widget.library.satellite),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          children: [
            MapButton(
              text: _tilted ? '2D' : '3D',
              tooltip: _tilted ? 'Switch to 2D' : 'Switch to 3D',
              onPressed: () {
                setState(() => _tilted = !_tilted);
                _map.currentState?.setPitch(_tilted ? 55 : 0);
              },
            ),
            const SizedBox(height: 10),
            MapButton(
              icon: _showLocation
                  ? Icons.my_location
                  : Icons.location_searching,
              tooltip: 'My location',
              active: _showLocation,
              onPressed: _goToMe,
            ),
          ],
        ),
      ],
    ),
  );

  Widget _panel(BuildContext context, ScrollController scroll) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      elevation: 10,
      shadowColor: Colors.black54,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      clipBehavior: Clip.antiAlias,
      child: ListView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: colors.onSurface.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: widget.library,
            builder: (context, _) => _panelContent(),
          ),
        ],
      ),
    );
  }

  Widget _panelContent() {
    if (_selected case final place?) {
      final me = _me;
      return PlaceDetails(
        place: place,
        library: widget.library,
        loading: _loadingDetails,
        onClose: _closePlace,
        onNavigate: () => _navigateTo(place),
        distance: me == null
            ? null
            : place.distanceTo(me.latitude, me.longitude),
      );
    }
    return switch (_tab) {
      _Tab.me => MePage(
        library: widget.library,
        onPlace: _openPlace,
        onChoose: _chooseFor,
      ),
      _Tab.routes => RoutesPage(
        planner: _planner,
        onStart: _startTrip,
        library: widget.library,
        onChoose: (set) => _choosePlace('Where do you want to go?', set),
      ),
      _Tab.explore => _category == null ? _explore() : _categoryResults(),
    };
  }

  Widget _explore() {
    final colors = Theme.of(context).colorScheme;
    final library = widget.library;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
          child: Material(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _search,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 15,
                ),
                child: Row(
                  children: [
                    Icon(Icons.search, color: colors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Where to?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        FrequentPlaces(
          home: library.home,
          work: library.work,
          onHome: () => library.home == null
              ? _chooseFor('Home', library.setHome)
              : _openPlace(library.home!),
          onWork: () => library.work == null
              ? _chooseFor('Work', library.setWork)
              : _openPlace(library.work!),
        ),
        CategoryGrid(onTap: _openCategory),
        if (library.recent.isNotEmpty) ...[
          const SectionTitle('Recent'),
          for (final place in library.recent.take(5))
            PlaceTile(
              place: place,
              icon: Icons.history,
              onTap: () => _openPlace(place),
            ),
        ],
      ],
    );
  }

  Widget _categoryResults() {
    final category = _category!;
    final from = _me ?? _centre;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          category.label,
          trailing: Row(
            children: [
              if (!_loadingResults)
                TextButton(
                  onPressed: () => _openCategory(category),
                  child: const Text('Search this area'),
                ),
              IconButton(
                tooltip: 'Close',
                onPressed: _closeCategory,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        if (_loadingResults)
          const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_resultsError case final error?)
          MessageView(
            icon: Icons.cloud_off,
            text: error,
            action: 'Try again',
            onAction: () => _openCategory(category),
          )
        else if (_results.isEmpty)
          const MessageView(
            icon: Icons.search_off,
            text: 'Nothing mapped within 5 km. Move the map and search again.',
          ),
        for (final place in _results)
          PlaceTile(
            place: place,
            icon: category.icon,
            distance: place.distanceTo(from.latitude, from.longitude),
            onTap: () => _openPlace(place),
          ),
      ],
    );
  }

  Widget _tabs() {
    final colors = Theme.of(context).colorScheme;
    return NavigationBar(
      height: 64,
      backgroundColor: colors.surface,
      indicatorColor: colors.secondaryContainer,
      selectedIndex: _tab.index,
      onDestinationSelected: (i) => _setTab(_Tab.values[i]),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.explore_outlined),
          selectedIcon: Icon(Icons.explore),
          label: 'Explore',
        ),
        NavigationDestination(
          icon: Icon(Icons.directions_outlined),
          selectedIcon: Icon(Icons.directions),
          label: 'Routes',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Me',
        ),
      ],
    );
  }

  void _showLayers() {
    final library = widget.library;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      // Some of the map stays in view, to see the change and to tap it closed.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      builder: (context) => SafeArea(
        child: ListenableBuilder(
          listenable: library,
          builder: (context, _) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SectionTitle('Map type'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: ChoiceCard(
                          icon: Icons.map_outlined,
                          text: 'Map',
                          chosen: !library.satellite,
                          onTap: () => library.satellite = false,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ChoiceCard(
                          icon: Icons.satellite_alt,
                          text: 'Satellite',
                          chosen: library.satellite,
                          onTap: () => library.satellite = true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SectionTitle('Navigation view'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<TripView>(
                    showSelectedIcon: false,
                    segments: [
                      for (final view in TripView.values)
                        ButtonSegment(value: view, label: Text(view.label)),
                    ],
                    selected: {library.tripView},
                    onSelectionChanged: (s) => library.tripView = s.first,
                  ),
                ),
                const SectionTitle('Colours'),
                ThemePicker(library: library),
                const SectionTitle('Map details'),
                SwitchListTile(
                  secondary: const Icon(Icons.landscape_outlined),
                  title: const Text('Natural colours'),
                  subtitle: Text(
                    library.satellite
                        ? 'Not used on satellite images'
                        : 'Green, sand and blue on the day map',
                  ),
                  value: library.naturalColors && !library.satellite,
                  onChanged: library.satellite
                      ? null
                      : (on) => library.naturalColors = on,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.apartment),
                  title: const Text('3D buildings'),
                  subtitle: library.satellite
                      ? const Text('Not shown on satellite images')
                      : null,
                  value: library.buildings3d && !library.satellite,
                  onChanged: library.satellite
                      ? null
                      : (on) => library.buildings3d = on,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.traffic),
                  title: const Text('Live traffic'),
                  value: library.showTraffic,
                  onChanged: (on) => library.showTraffic = on,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.storefront),
                  title: const Text('Places on the map'),
                  value: library.showPlaces,
                  onChanged: (on) => library.showPlaces = on,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.dark_mode_outlined),
                  title: const Text('Night map'),
                  value: Theme.of(context).brightness == Brightness.dark,
                  onChanged: (on) =>
                      library.themeMode = on ? ThemeMode.dark : ThemeMode.light,
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
