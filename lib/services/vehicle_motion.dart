import 'dart:math' as math;

import '../models/trip_route.dart';
import 'route_tracker.dart';

/// Where to draw the vehicle at any moment.
///
/// The phone gives a position about once a second, and always a little late.
/// This works out where the vehicle must be now from its speed, moves it along
/// the route, and lets small corrections fade in instead of jumping.
class VehicleMotion {
  static const _fadeSeconds = 0.6;

  /// Without news for longer than this, the vehicle stops where it is.
  static const _longestGuess = 2.5;

  TripRoute? _route;
  Progress? _progress;
  double _speed = 0;
  double? _heading;
  late DateTime _measured;

  // What was wrong at the last position: along the route, or metres east and
  // north when it isn't on the same route any more.
  double _errorAlong = 0;
  (double, double) _error = (0, 0);
  late DateTime _correctedAt;

  double? _shownAlong;
  ({GeoPoint point, double bearing})? _shown;
  DateTime? _shownAt;

  bool get _onRoute => !_progress!.offRoute && !_progress!.away;

  /// Metres along the route that are drawn, or null when off the route.
  double? get along => _shownAlong;

  void update(TripRoute route, Progress progress, Fix fix, DateTime now) {
    final before = _progress == null ? null : at(now);
    final beforeAlong = identical(_route, route) ? _shownAlong : null;
    _route = route;
    _progress = progress;
    _speed = progress.arrived || fix.speed < 0.7 ? 0 : fix.speed;
    _heading = fix.heading;
    final late = fix.time == null
        ? 0
        : now.difference(fix.time!).inMilliseconds.clamp(0, 1500);
    _measured = now.subtract(Duration(milliseconds: late));
    _correctedAt = now;
    _errorAlong = 0;
    _error = (0, 0);
    if (before == null) return;
    if (_onRoute && beforeAlong != null) {
      final error = beforeAlong - _targetAlong(now);
      if (error.abs() < 40) {
        _errorAlong = error;
        return;
      }
    }
    _shownAlong = null;
    final (x, y) = offsetMetres(_target(now), before.point);
    // After a long gap, going there at once is better than flying there.
    if (x * x + y * y < 150 * 150) _error = (x, y);
  }

  /// Seconds the vehicle has moved on since it was measured.
  double _since(DateTime now) =>
      (now.difference(_measured).inMilliseconds / 1000).clamp(
        0.0,
        _longestGuess,
      );

  double _targetAlong(DateTime now) =>
      math.min(_progress!.travelled + _speed * _since(now), _route!.length);

  GeoPoint _target(DateTime now) {
    if (_onRoute) return _route!.pointAt(_targetAlong(now));
    final heading = _heading;
    if (heading == null) return _progress!.point;
    final metres = _speed * _since(now), angle = heading * math.pi / 180;
    return movedBy(
      _progress!.point,
      metres * math.sin(angle),
      metres * math.cos(angle),
    );
  }

  /// The vehicle at [now], or null before the first position.
  ({GeoPoint point, double bearing})? at(DateTime now) {
    final progress = _progress, route = _route;
    if (progress == null || route == null) return null;
    final fade = math.exp(
      -now.difference(_correctedAt).inMilliseconds / 1000 / _fadeSeconds,
    );
    final GeoPoint point;
    final double bearing;
    if (_onRoute) {
      var along = _targetAlong(now) + _errorAlong * fade;
      // A guess that went too far waits; a vehicle never slides backwards.
      along = math.max(along, _shownAlong ?? 0).clamp(0.0, route.length);
      _shownAlong = along;
      final (x, y) = _error;
      point = movedBy(route.pointAt(along), x * fade, y * fade);
      bearing = bearingBetween(
        route.pointAt(math.max(0, math.min(along, route.length - 1) - 4)),
        route.pointAt(math.min(along + 10, route.length)),
      );
    } else {
      _shownAlong = null;
      final (x, y) = _error;
      point = movedBy(_target(now), x * fade, y * fade);
      bearing = progress.bearing;
    }
    final last = _shown, lastAt = _shownAt;
    var turned = bearing;
    if (last != null && lastAt != null) {
      final passed = now.difference(lastAt).inMilliseconds / 1000;
      final part = 1 - math.exp(-math.max(0, passed) / 0.35);
      final turn = (bearing - last.bearing + 540) % 360 - 180;
      turned = (last.bearing + turn * part + 360) % 360;
    }
    _shownAt = now;
    return _shown = (point: point, bearing: turned);
  }
}
