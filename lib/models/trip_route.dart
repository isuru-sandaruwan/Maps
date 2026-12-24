import 'dart:math' as math;

typedef GeoPoint = ({double latitude, double longitude});

const _radius = 6371000.0, _rad = math.pi / 180;

/// Metres east and north of [from] to [to]. Exact enough over a few
/// kilometres, which is all that following a route needs.
(double, double) offsetMetres(GeoPoint from, GeoPoint to) => (
  (to.longitude - from.longitude) *
      _rad *
      _radius *
      math.cos(from.latitude * _rad),
  (to.latitude - from.latitude) * _rad * _radius,
);

double metresBetween(GeoPoint a, GeoPoint b) {
  final (x, y) = offsetMetres(a, b);
  return math.sqrt(x * x + y * y);
}

/// Direction of travel in degrees clockwise from north, 0 to 360.
double bearingBetween(GeoPoint a, GeoPoint b) {
  final (x, y) = offsetMetres(a, b);
  return (math.atan2(x, y) / _rad + 360) % 360;
}

/// The smaller angle between two directions, 0 to 180.
double angleBetween(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

/// How to travel, with the name the route server uses for it.
enum TravelMode {
  driving('auto', 'Drive'),
  motorcycle('motorcycle', 'Motorbike'),
  cycling('bicycle', 'Cycle'),
  walking('pedestrian', 'Walk');

  const TravelMode(this.code, this.label);
  final String code;
  final String label;

  bool get isMotor => this == driving || this == motorcycle;
}

/// One lane of the road before a turn.
class RouteLane {
  const RouteLane(this.directions, this.use);

  /// Which ways the lane goes: 2 ahead, 4, 8 and 16 left, 32, 64 and 128
  /// right (sharp to slight on the left, slight to sharp on the right), 256
  /// back. Values are added together.
  final int directions;

  /// The one direction to take from this lane, or 0 when it's the wrong lane.
  final int use;
}

/// One instruction, given where it has to be followed.
class RouteStep {
  const RouteStep({
    required this.type,
    required this.instruction,
    required this.streets,
    required this.start,
    required this.length,
    required this.seconds,
    this.alert,
    this.now,
    this.after,
    this.lanes = const [],
    this.roundaboutExit,
  });

  /// Valhalla's number for the kind of manoeuvre, such as 10 for a right turn.
  final int type;
  final String instruction;
  final List<String> streets;

  /// Metres from the start of the route to this instruction.
  final double start;

  /// Metres and seconds from this instruction to the next one.
  final double length;
  final double seconds;

  /// Spoken well before, right before, and after the manoeuvre.
  final String? alert;
  final String? now;
  final String? after;
  final List<RouteLane> lanes;
  final int? roundaboutExit;

  bool get isDestination => type >= 4 && type <= 6;
}

class TripRoute {
  TripRoute({
    required this.points,
    required this.steps,
    required this.seconds,
    this.hasToll = false,
    this.hasHighway = false,
    this.hasFerry = false,
  }) : along = _measure(points);

  final List<GeoPoint> points;
  final List<RouteStep> steps;

  /// Travel time without live traffic.
  final double seconds;
  final bool hasToll;
  final bool hasHighway;
  final bool hasFerry;

  /// Metres from the start to each of [points].
  final List<double> along;

  double get length => along.last;

  /// The road that most of the route is on.
  String get via {
    final metres = <String, double>{};
    for (final step in steps) {
      if (step.streets.isNotEmpty) {
        metres.update(
          step.streets.first,
          (m) => m + step.length,
          ifAbsent: () => step.length,
        );
      }
    }
    if (metres.isEmpty) return '';
    return metres.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
  }

  static List<double> _measure(List<GeoPoint> points) {
    var total = 0.0;
    return [
      for (var i = 0; i < points.length; i++)
        i == 0 ? 0 : total += metresBetween(points[i - 1], points[i]),
    ];
  }

  /// Reads the `trip` object of a Valhalla answer.
  factory TripRoute.fromValhalla(Map<String, dynamic> trip) {
    final leg = (trip['legs'] as List).first as Map<String, dynamic>;
    final summary = trip['summary'] as Map<String, dynamic>;
    final points = decodePolyline(leg['shape'] as String);
    if (points.length < 2) throw const FormatException('Route has no shape');
    final along = _measure(points);
    final steps = [
      for (final m in (leg['maneuvers'] as List).cast<Map<String, dynamic>>())
        RouteStep(
          type: (m['type'] as num).toInt(),
          instruction: m['instruction'] as String? ?? '',
          streets:
              ((m['begin_street_names'] ?? m['street_names']) as List? ??
                      const [])
                  .cast<String>(),
          start: along[(m['begin_shape_index'] as num).toInt()],
          length:
              along[(m['end_shape_index'] as num).toInt()] -
              along[(m['begin_shape_index'] as num).toInt()],
          seconds: (m['time'] as num).toDouble(),
          alert: m['verbal_transition_alert_instruction'] as String?,
          now: m['verbal_pre_transition_instruction'] as String?,
          after: m['verbal_post_transition_instruction'] as String?,
          roundaboutExit: (m['roundabout_exit_count'] as num?)?.toInt(),
          lanes: [
            for (final lane
                in (m['lanes'] as List? ?? const [])
                    .cast<Map<String, dynamic>>())
              RouteLane(
                (lane['directions'] as num? ?? 0).toInt(),
                ((lane['active'] ?? lane['valid'] ?? 0) as num).toInt(),
              ),
          ],
        ),
    ];
    return TripRoute(
      points: points,
      steps: steps,
      seconds: (summary['time'] as num).toDouble(),
      hasToll: summary['has_toll'] == true,
      hasHighway: summary['has_highway'] == true,
      hasFerry: summary['has_ferry'] == true,
    );
  }
}

/// Decodes the compact text form of a line, with six decimal places.
List<GeoPoint> decodePolyline(String text) {
  final points = <GeoPoint>[];
  var i = 0, lat = 0, lon = 0;
  int next() {
    var value = 0, shift = 0, byte = 0;
    do {
      byte = text.codeUnitAt(i++) - 63;
      value += (byte & 31) << shift;
      shift += 5;
    } while (byte >= 32);
    return value.isOdd ? -((value + 1) ~/ 2) : value ~/ 2;
  }

  while (i < text.length) {
    lat += next();
    lon += next();
    points.add((latitude: lat / 1e6, longitude: lon / 1e6));
  }
  return points;
}

String formatDuration(double seconds) {
  final minutes = math.max(1, (seconds / 60).round());
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return rest == 0 ? '${minutes ~/ 60} h' : '${minutes ~/ 60} h $rest min';
}
