import 'package:flutter/foundation.dart';

import '../models/place.dart';
import '../models/trip_route.dart';
import 'route_service.dart';

/// The trip being planned: where to, how, and the routes found for it.
class TripPlanner extends ChangeNotifier {
  TripPlanner(this.service, {required this.locate});

  final RouteService service;

  /// Finds the phone. Returns null after telling the person why it couldn't.
  final Future<GeoPoint?> Function() locate;

  /// More would make the list hard to use, and Mapbox takes 25 places at most.
  static const mostStops = 9;

  /// All places to go to, in order. The last one is the destination.
  List<Place> places = const [];
  Place? get destination => places.lastOrNull;
  List<Place> get stops =>
      places.isEmpty ? const [] : places.sublist(0, places.length - 1);

  TravelMode mode = TravelMode.driving;
  bool avoidTolls = false;
  bool avoidHighways = false;

  List<TripRoute> routes = const [];
  int selected = 0;
  bool loading = false;
  String? error;
  int _request = 0;

  TripRoute? get route => routes.elementAtOrNull(selected);

  /// Goes to [place] before the destination.
  Future<void> addStop(Place place) =>
      _planThrough([...stops, place, ?destination]);

  Future<void> removePlace(int index) =>
      _planThrough([...places]..removeAt(index));

  Future<void> movePlace(int from, int to) {
    final moved = [...places];
    moved.insert(to, moved.removeAt(from));
    return _planThrough(moved);
  }

  Future<void> _planThrough(List<Place> all) {
    places = all;
    return plan();
  }

  /// Plans the trip again after changing what is given. [to] replaces only the
  /// destination, and the stops before it stay.
  Future<void> plan({
    Place? to,
    TravelMode? by,
    bool? withoutTolls,
    bool? withoutHighways,
  }) async {
    if (to != null) places = [...stops, to];
    mode = by ?? mode;
    avoidTolls = withoutTolls ?? avoidTolls;
    avoidHighways = withoutHighways ?? avoidHighways;
    routes = const [];
    selected = 0;
    error = null;
    final place = destination;
    final request = ++_request;
    loading = place != null;
    notifyListeners();
    if (place == null) return;

    List<TripRoute> found = const [];
    String? problem;
    final from = await locate();
    if (request != _request) return;
    if (from == null) {
      problem = 'Your location is needed to plan a route.';
    } else {
      try {
        found = await service.routes(
          [
            from,
            for (final p in places)
              (latitude: p.latitude, longitude: p.longitude),
          ],
          mode: mode,
          avoidTolls: avoidTolls,
          avoidHighways: avoidHighways,
        );
      } on RouteException catch (e) {
        problem = e.message;
      }
    }
    if (request != _request) return;
    routes = found;
    error = problem;
    loading = false;
    notifyListeners();
  }

  void select(int index) {
    selected = index;
    notifyListeners();
  }

  void clear() {
    _request++;
    places = const [];
    routes = const [];
    loading = false;
    error = null;
    notifyListeners();
  }
}
