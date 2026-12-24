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

  Place? destination;
  TravelMode mode = TravelMode.driving;
  bool avoidTolls = false;
  bool avoidHighways = false;

  List<TripRoute> routes = const [];
  int selected = 0;
  bool loading = false;
  String? error;
  int _request = 0;

  TripRoute? get route => routes.elementAtOrNull(selected);

  Future<void> plan({
    Place? to,
    TravelMode? by,
    bool? withoutTolls,
    bool? withoutHighways,
  }) async {
    destination = to ?? destination;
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
          from,
          (latitude: place.latitude, longitude: place.longitude),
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
    destination = null;
    routes = const [];
    loading = false;
    error = null;
    notifyListeners();
  }
}
