import 'dart:math' as math;

import '../models/trip_route.dart';

/// One position from the phone.
class Fix {
  const Fix(
    this.point, {
    this.accuracy = 5,
    this.speed = 0,
    this.heading,
    this.time,
  });

  final GeoPoint point;

  /// Metres the position may be wrong by.
  final double accuracy;

  /// Metres per second.
  final double speed;

  /// Direction of travel in degrees, or null when standing still.
  final double? heading;

  /// When the phone was there.
  final DateTime? time;
}

/// Where a trip stands after a [Fix].
class Progress {
  const Progress({
    required this.point,
    required this.bearing,
    required this.travelled,
    required this.segment,
    required this.step,
    required this.toStep,
    required this.metresLeft,
    required this.secondsLeft,
    required this.offRoute,
    required this.arrived,
    this.away = false,
    this.doubtful = false,
  });

  /// The position moved onto the route, or as measured when off the route.
  final GeoPoint point;
  final double bearing;

  /// Metres along the route.
  final double travelled;

  /// Position in [TripRoute.points] of the last point passed.
  final int segment;

  /// Position in [TripRoute.steps] of the next instruction to follow.
  final int step;
  final double toStep;
  final double metresLeft;
  final double secondsLeft;
  final bool offRoute;
  final bool arrived;

  /// Too far from the route to be drawn on it.
  final bool away;

  /// Looks like the start of a missed turn, but isn't certain yet.
  final bool doubtful;
}

/// Follows positions along a route, and decides what to say and when.
class RouteTracker {
  RouteTracker(this.route, this.mode);

  final TripRoute route;
  final TravelMode mode;

  double _travelled = 0;
  int _segment = 0;
  DateTime? _last;
  int _strayed = 0;
  double _strayedFor = 0;
  bool _arrived = false;
  final _said = <String>{};

  /// How far along the route positions may be matched. A trip with stops must
  /// not jump to the road after a stop that wasn't visited.
  double limit = double.infinity;

  Progress update(Fix fix) {
    final tolerance = math.max(
      mode == TravelMode.walking ? 25.0 : 35.0,
      math.min(fix.accuracy * 1.5, 80.0),
    );
    // Look near the last position first. Roads that cross or run beside
    // themselves would otherwise make the position jump along the route.
    var match = _nearest(
      fix.point,
      _travelled - 60,
      math.min(_travelled + 600, limit),
      fix,
    );
    if (match.distance > tolerance) {
      final anywhere = _nearest(
        fix.point,
        0,
        math.min(route.length, limit),
        fix,
      );
      if (anywhere.distance <= tolerance) match = anywhere;
    }

    final roadBearing = _bearingAt(match.segment);
    final heading = fix.heading;
    final wrongWay =
        heading != null &&
        fix.speed > 3 &&
        angleBetween(heading, roadBearing) > 120;
    final away = match.distance > tolerance;
    // Beside the road and heading somewhere else: a missed turn, long before
    // the distance alone shows it.
    final leaving =
        !away &&
        mode.isMotor &&
        heading != null &&
        fix.speed > 3 &&
        fix.accuracy <= 20 &&
        match.distance > math.max(12, fix.accuracy * 1.2) &&
        route.length - match.along > 60 &&
        _turnedFrom(heading, match.along) > 40;

    // One bad position is not a wrong turn, so wait for a few in a row.
    final time = fix.time, last = _last;
    final passed = time == null || last == null
        ? 1.0
        : (time.difference(last).inMilliseconds / 1000).clamp(0.0, 3.0);
    _last = time;
    if (away || leaving || wrongWay) {
      if (_strayed++ > 0) _strayedFor += passed;
    } else {
      _strayed = 0;
      _strayedFor = 0;
    }
    final needed = wrongWay && !away
        ? 3.0
        : fix.accuracy > 30
        ? 3.0
        : 1.0;
    final offRoute = _strayed > 1 && _strayedFor >= needed;

    if (!away) {
      _travelled = match.along;
      _segment = match.segment;
    }
    final left = route.length - _travelled;
    _arrived = _arrived || left < (mode.isMotor ? 30 : 15) && !away;

    var next = route.steps.indexWhere((s) => s.start > _travelled + 1, 1);
    if (next < 0) next = route.steps.length - 1;
    final toStep = math.max(0.0, route.steps[next].start - _travelled);
    final current = route.steps[next - 1];
    var seconds = current.length <= 0
        ? 0.0
        : current.seconds * (toStep / current.length).clamp(0.0, 1.0);
    for (final step in route.steps.skip(next)) {
      seconds += step.seconds;
    }
    return Progress(
      point: away ? fix.point : match.point,
      bearing: away || wrongWay ? heading ?? roadBearing : roadBearing,
      travelled: _travelled,
      segment: _segment,
      step: next,
      toStep: toStep,
      metresLeft: left,
      secondsLeft: seconds,
      offRoute: offRoute,
      arrived: _arrived,
      away: away,
      doubtful: _strayed > 0,
    );
  }

  /// Seconds of travel from [metres] along the route to its end.
  double secondsAfter(double metres) => route.steps
      .where((s) => s.start >= metres - 1)
      .fold(0, (sum, s) => sum + s.seconds);

  /// The smallest angle between [heading] and the road just ahead of [along].
  double _turnedFrom(double heading, double along) {
    var least = 180.0;
    for (var i = 0; i < route.points.length - 1; i++) {
      if (route.along[i + 1] <= along + 1) continue;
      if (route.along[i] > along + 40) break;
      least = math.min(least, angleBetween(heading, _bearingAt(i)));
    }
    return least;
  }

  /// What to say at the start of the route.
  String? get opening => route.steps.first.instruction;

  /// What to say now, or null for nothing. Each thing is said once.
  String? announcement(Progress progress, double speed) {
    if (progress.offRoute) return null;
    final index = progress.step, step = route.steps[index];
    final distance = progress.toStep;
    if (progress.arrived) {
      return _once('arrived')
          ? _orElse(route.steps.last.instruction, 'You have arrived.')
          : null;
    }
    // About eight seconds before the turn, so there is time to act.
    final near = mode.isMotor
        ? (speed * 8).clamp(45.0, 220.0)
        : mode == TravelMode.cycling
        ? 40.0
        : 20.0;
    if (distance <= near) {
      _said.add('$index far');
      return _once('$index near') ? step.instruction : null;
    }
    final far = mode.isMotor
        ? (speed > 17 ? 1000.0 : 400.0)
        : mode == TravelMode.cycling
        ? 200.0
        : 80.0;
    if (distance <= far) {
      if (!_once('$index far') || distance < near + 60) return null;
      final text = step.instruction;
      if (text.isEmpty) return null;
      return 'In ${spokenDistance(distance)}, '
          '${text[0].toLowerCase()}${text.substring(1)}';
    }
    // A long stretch follows: say so, to show that nothing was missed.
    final previous = route.steps[index - 1];
    if (index > 1 &&
        previous.length > 1500 &&
        progress.travelled - previous.start > 40 &&
        progress.travelled - previous.start < 300 &&
        _once('$index after')) {
      return 'Continue for ${spokenDistance(distance)}.';
    }
    return null;
  }

  /// Takes over from [old] on the same road, so that nothing is said twice.
  void resume(RouteTracker old, Progress progress) {
    for (final part in ['far', 'near', 'after']) {
      if (old._said.contains('${progress.step} $part')) _said.add('1 $part');
    }
  }

  /// Whether [other] leads along what is left of this route.
  bool isFollowedBy(TripRoute other) {
    const samples = 40;
    var apart = 0;
    for (var i = 0; i <= samples; i++) {
      final at = other.points[(other.points.length - 1) * i ~/ samples];
      if (_nearest(at, _travelled - 100, route.length).distance > 40) apart++;
    }
    return apart <= 1;
  }

  static String _orElse(String text, String other) =>
      text.isEmpty ? other : text;

  bool _once(String key) => _said.add(key);

  double _bearingAt(int segment) =>
      bearingBetween(route.points[segment], route.points[segment + 1]);

  ({double distance, double along, int segment, GeoPoint point}) _nearest(
    GeoPoint at,
    double from,
    double to, [
    Fix? fix,
  ]) {
    final points = route.points, along = route.along;
    var best = (
      distance: double.infinity,
      along: _travelled,
      segment: _segment,
      point: at,
    );
    var least = double.infinity;
    final heading = (fix?.speed ?? 0) > 3 ? fix?.heading : null;
    for (var i = 0; i < points.length - 1; i++) {
      if (along[i + 1] < from) continue;
      if (along[i] > to) break;
      final length = along[i + 1] - along[i];
      if (length <= 0) continue;
      final (bx, by) = offsetMetres(points[i], points[i + 1]);
      final (px, py) = offsetMetres(points[i], at);
      final t = ((px * bx + py * by) / (bx * bx + by * by)).clamp(0.0, 1.0);
      final dx = px - t * bx, dy = py - t * by;
      final distance = math.sqrt(dx * dx + dy * dy);
      // Where the route comes back along the same road, the direction tells
      // which way the vehicle is going.
      final score =
          heading != null && angleBetween(heading, _bearingAt(i)) > 100
          ? distance + 25
          : distance;
      if (score < least) {
        least = score;
        final a = points[i], b = points[i + 1];
        best = (
          distance: distance,
          along: along[i] + t * length,
          segment: i,
          point: (
            latitude: a.latitude + (b.latitude - a.latitude) * t,
            longitude: a.longitude + (b.longitude - a.longitude) * t,
          ),
        );
      }
    }
    return best;
  }
}

String spokenDistance(double metres) {
  if (metres >= 950) {
    final km = (metres / 100).round() / 10;
    return km == 1
        ? '1 kilometer'
        : '${km % 1 == 0 ? km.round() : km} kilometers';
  }
  final step = metres > 100 ? 50 : 10;
  return '${math.max(step, (metres / step).round() * step)} meters';
}
