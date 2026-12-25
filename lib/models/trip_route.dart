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

/// [from] moved by metres east and north.
GeoPoint movedBy(GeoPoint from, double east, double north) => (
  latitude: from.latitude + north / _radius / _rad,
  longitude:
      from.longitude + east / _radius / _rad / math.cos(from.latitude * _rad),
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

/// Points along [line], from its start to its end, [metres] apart or less.
List<GeoPoint> evenPoints(List<GeoPoint> line, double metres) => [
  for (final (i, from) in line.indexed)
    if (i == line.length - 1)
      from
    else ...[
      for (
        var n = (metresBetween(from, line[i + 1]) / metres).ceil(), k = 0;
        k < n;
        k++
      )
        (
          latitude:
              from.latitude + (line[i + 1].latitude - from.latitude) * k / n,
          longitude:
              from.longitude + (line[i + 1].longitude - from.longitude) * k / n,
        ),
    ],
];

/// How to travel, with Mapbox's name for it. Mapbox has none for motorbikes.
enum TravelMode {
  driving('driving-traffic', 'Drive'),
  motorcycle('driving-traffic', 'Motorbike'),
  cycling('cycling', 'Cycle'),
  walking('walking', 'Walk');

  const TravelMode(this.code, this.label);
  final String code;
  final String label;

  bool get isMotor => this == driving || this == motorcycle;
}

/// What to do at an instruction.
enum Turn {
  straight,
  slightRight,
  right,
  sharpRight,
  uTurn,
  sharpLeft,
  left,
  slightLeft,
  rampRight,
  rampLeft,
  forkRight,
  forkLeft,
  merge,
  roundabout,
  arrive,
}

/// How busy a stretch of road is now.
enum Traffic { unknown, low, moderate, heavy, severe }

enum StopKind { toll, restArea }

/// A toll gate or rest area on the way, in metres from the start.
typedef RouteStop = ({StopKind kind, double at});

enum SignKind { trafficLight, railwayCrossing }

/// A traffic light or railway crossing on the way, in metres from the start.
typedef RouteSign = ({SignKind kind, double at});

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
    required this.turn,
    required this.instruction,
    required this.streets,
    required this.start,
    required this.length,
    required this.seconds,
    this.lanes = const [],
    this.roundaboutExit,
  });

  final Turn turn;

  /// Shown, and spoken before the turn.
  final String instruction;
  final List<String> streets;

  /// Metres from the start of the route to this instruction.
  final double start;

  /// Metres and seconds from this instruction to the next one.
  final double length;
  final double seconds;
  final List<RouteLane> lanes;
  final int? roundaboutExit;

  bool get isDestination => turn == Turn.arrive;
}

class TripRoute {
  TripRoute({
    required this.points,
    required this.steps,
    required this.seconds,
    this.usualSeconds,
    this.traffic = const [],
    this.limits = const [],
    this.stops = const [],
    this.signs = const [],
    this.hasToll = false,
    this.hasFerry = false,
    List<double>? legEnds,
  }) : along = _measure(points) {
    this.legEnds = legEnds ?? [along.last];
  }

  final List<GeoPoint> points;
  final List<RouteStep> steps;

  /// Travel time in the traffic there is now, and in the usual traffic.
  final double seconds;
  final double? usualSeconds;

  /// Traffic, and speed limits in km/h, from each of [points] to the next.
  /// Empty when nothing is known.
  final List<Traffic> traffic;
  final List<int?> limits;

  /// In the order they are passed.
  final List<RouteStop> stops;
  final List<RouteSign> signs;
  final bool hasToll;
  final bool hasFerry;

  /// Metres from the start to each of [points].
  final List<double> along;

  double get length => along.last;

  /// Metres from the start to each stop of the person, and to the end.
  late final List<double> legEnds;

  /// The place [metres] from the start.
  GeoPoint pointAt(double metres) {
    if (metres <= 0) return points.first;
    if (metres >= length) return points.last;
    var low = 0, high = points.length - 1;
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      along[middle] <= metres ? low = middle : high = middle;
    }
    final span = along[high] - along[low];
    final t = span <= 0 ? 0.0 : (metres - along[low]) / span;
    final a = points[low], b = points[high];
    return (
      latitude: a.latitude + (b.latitude - a.latitude) * t,
      longitude: a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  /// The part of the line between two distances from the start.
  List<GeoPoint> part(double from, double to) => [
    pointAt(from),
    for (final (i, metres) in along.indexed)
      if (metres > from && metres < to) points[i],
    pointAt(to),
  ];

  /// The part of the line that shows how to turn at [step], or an empty list
  /// where the way just goes on or ends.
  List<GeoPoint> turnLine(int step) {
    final turn = steps[step];
    if (turn.isDestination || turn.turn == Turn.straight) return const [];
    final next = steps.elementAtOrNull(step + 1)?.start ?? length;
    // Around a roundabout, up to the road that leaves it.
    final end = turn.turn == Turn.roundabout && next - turn.start < 150
        ? next + 20
        : turn.start + 30;
    return part(math.max(0, turn.start - 35), math.min(end, length));
  }

  bool get hasTraffic => traffic.any((t) => t != Traffic.unknown);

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

  /// Reads a route of Mapbox's Directions API, with lines in six decimals.
  factory TripRoute.fromMapbox(Map<String, dynamic> json) {
    final points = decodePolyline(json['geometry'] as String);
    if (points.length < 2) throw const FormatException('Route has no shape');
    final along = _measure(points), last = points.length - 1;
    final steps = <RouteStep>[];
    final stops = <RouteStop>[];
    final signs = <RouteSign>[];
    final legEnds = <double>[];
    final traffic = List.filled(last, Traffic.unknown);
    final limits = List<int?>.filled(last, null);
    var hasToll = false, hasFerry = false;

    // The line of the route is the lines of all steps joined together.
    var index = 0;
    for (final leg in (json['legs'] as List).cast<Map<String, dynamic>>()) {
      final raw = (leg['steps'] as List).cast<Map<String, dynamic>>();
      final lines = [
        for (final step in raw) decodePolyline(step['geometry'] as String),
      ];
      // The line may hold the place of a stop twice.
      if (legEnds.isNotEmpty &&
          index < last &&
          points[index + 1] == points[index] &&
          lines.first.length > 1 &&
          lines.first[1] != points[index + 1]) {
        index++;
      }
      final legStart = index;
      final starts = <int>[];
      for (final line in lines) {
        starts.add(math.min(index, last));
        // The last step is the arrival, whose line is one point twice.
        if (starts.length < raw.length) index += math.max(0, line.length - 1);
      }
      if (index > last) {
        throw const FormatException('Steps do not match the route');
      }

      for (final (i, step) in raw.indexed) {
        final maneuver = step['maneuver'] as Map<String, dynamic>;
        final crossings = (step['intersections'] as List? ?? const [])
            .cast<Map<String, dynamic>>();
        for (final crossing in crossings) {
          final classes = crossing['classes'] as List? ?? const [];
          hasToll |= classes.contains('toll');
          final kind = crossing['toll_collection'] != null
              ? StopKind.toll
              : crossing['rest_stop'] != null
              ? StopKind.restArea
              : null;
          final inLeg = (crossing['geometry_index'] as num?)?.toInt();
          final sign = crossing['traffic_signal'] == true
              ? SignKind.trafficLight
              : crossing['railway_crossing'] == true
              ? SignKind.railwayCrossing
              : null;
          if (sign != null && inLeg != null && legStart + inLeg <= last) {
            signs.add((kind: sign, at: along[legStart + inLeg]));
          }
          if (kind != null && inLeg != null && legStart + inLeg <= last) {
            stops.add((kind: kind, at: along[legStart + inLeg]));
            hasToll |= kind == StopKind.toll;
          }
        }
        hasFerry |= step['mode'] == 'ferry';
        final start = along[starts[i]];
        final end = i + 1 < raw.length ? along[starts[i + 1]] : start;
        final modifier = maneuver['modifier'] as String?;
        steps.add(
          RouteStep(
            turn: _turn(maneuver['type'] as String? ?? '', modifier),
            instruction: maneuver['instruction'] as String? ?? '',
            streets: {
              for (final key in ['ref', 'name'])
                if (step[key] case final String text when text.isNotEmpty)
                  ...text.split(';').map((s) => s.trim()),
            }.toList(),
            start: start,
            length: end - start,
            seconds: (step['duration'] as num).toDouble(),
            roundaboutExit: (maneuver['exit'] as num?)?.toInt(),
            lanes: [
              for (final lane
                  in (crossings.firstOrNull?['lanes'] as List? ?? const [])
                      .cast<Map<String, dynamic>>())
                _lane(lane, modifier),
            ],
          ),
        );
      }
      legEnds.add(along[index]);

      final notes = leg['annotation'] as Map<String, dynamic>? ?? const {};
      void perSegment<T>(String key, List<T> to, T Function(Object?) read) {
        final list = notes[key] as List? ?? const [];
        if (list.length != index - legStart) return;
        for (final (i, item) in list.indexed) {
          to[legStart + i] = read(item);
        }
      }

      // Mapbox tells it as a word, as a number up to 100, or both.
      perSegment('congestion_numeric', traffic, _traffic);
      if (notes['congestion'] != null) {
        perSegment(
          'congestion',
          traffic,
          (c) => Traffic.values.asNameMap()[c] ?? Traffic.unknown,
        );
      }
      perSegment('maxspeed', limits, _kmh);
    }
    if (index != last) {
      throw const FormatException('Steps do not match the route');
    }

    return TripRoute(
      points: points,
      steps: steps,
      seconds: (json['duration'] as num).toDouble(),
      usualSeconds: (json['duration_typical'] as num?)?.toDouble(),
      traffic: traffic,
      limits: limits,
      stops: stops..sort((a, b) => a.at.compareTo(b.at)),
      signs: signs,
      hasToll: hasToll,
      hasFerry: hasFerry,
      legEnds: legEnds,
    );
  }

  /// The same steps as in Mapbox's own navigation.
  static Traffic _traffic(Object? congestion) => switch (congestion) {
    final num c when c >= 80 => Traffic.severe,
    final num c when c >= 60 => Traffic.heavy,
    final num c when c >= 40 => Traffic.moderate,
    num _ => Traffic.low,
    _ => Traffic.unknown,
  };

  static int? _kmh(Object? limit) => switch (limit) {
    {'speed': final num speed, 'unit': 'mph'} => (speed * 1.609344).round(),
    {'speed': final num speed} => speed.round(),
    _ => null,
  };

  static const _directions = {
    'straight': 2,
    'sharp left': 4,
    'left': 8,
    'slight left': 16,
    'slight right': 32,
    'right': 64,
    'sharp right': 128,
    'uturn': 256,
  };

  static RouteLane _lane(Map<String, dynamic> lane, String? modifier) {
    final ways = (lane['indications'] as List? ?? const []).cast<String>();
    final use = lane['valid'] == true;
    final way = lane['valid_indication'] as String?;
    return RouteLane(
      ways.fold(0, (sum, w) => sum | (_directions[w] ?? 0)),
      use ? _directions[way ?? modifier] ?? _directions['straight']! : 0,
    );
  }

  static Turn _turn(String type, String? modifier) {
    final left = modifier?.endsWith('left') ?? false;
    final right = modifier?.endsWith('right') ?? false;
    return switch (type) {
      'arrive' => Turn.arrive,
      'depart' => Turn.straight,
      'merge' => Turn.merge,
      'on ramp' || 'off ramp' when left => Turn.rampLeft,
      'on ramp' || 'off ramp' when right => Turn.rampRight,
      'fork' when left => Turn.forkLeft,
      'fork' when right => Turn.forkRight,
      'roundabout' || 'rotary' => Turn.roundabout,
      _ => switch (modifier) {
        'uturn' => Turn.uTurn,
        'sharp left' => Turn.sharpLeft,
        'left' => Turn.left,
        'slight left' => Turn.slightLeft,
        'slight right' => Turn.slightRight,
        'right' => Turn.right,
        'sharp right' => Turn.sharpRight,
        _ => Turn.straight,
      },
    };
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
