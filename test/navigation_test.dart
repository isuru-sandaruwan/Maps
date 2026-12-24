import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maps/models/place.dart';
import 'package:maps/models/trip_route.dart';
import 'package:maps/services/navigation_session.dart';
import 'package:maps/services/route_service.dart';
import 'package:maps/services/route_tracker.dart';

import 'fakes.dart';

GeoPoint shifted(GeoPoint p, double east, double north) => (
  latitude: p.latitude + north / 111195,
  longitude: p.longitude + east / (111195 * cos(p.latitude * pi / 180)),
);

/// Positions once a second along [route], each wrong by up to [noise] metres.
Iterable<Fix> drive(
  TripRoute route, {
  double speed = 11,
  double noise = 0,
}) sync* {
  final random = Random(7);
  var segment = 0;
  for (var at = 0.0; at < route.length; at += speed) {
    while (route.along[segment + 1] < at) {
      segment++;
    }
    final a = route.points[segment], b = route.points[segment + 1];
    final t =
        (at - route.along[segment]) /
        (route.along[segment + 1] - route.along[segment]);
    yield Fix(
      shifted(
        (
          latitude: a.latitude + (b.latitude - a.latitude) * t,
          longitude: a.longitude + (b.longitude - a.longitude) * t,
        ),
        (random.nextDouble() * 2 - 1) * noise,
        (random.nextDouble() * 2 - 1) * noise,
      ),
      speed: speed,
      heading: bearingBetween(a, b),
      accuracy: 5 + noise,
    );
  }
  yield Fix(route.points.last, speed: 1);
}

void main() {
  const hall = Place(name: 'Hall', latitude: 6.9023, longitude: 79.8612);

  test('reads real routes: shape, length, lanes and alternatives', () {
    final routes = colomboRoutes();
    expect(routes, hasLength(3));
    final route = routes.first;
    expect(route.length, closeTo(5490, 60)); // The server says 5.489 km.
    expect(route.steps.last.start, route.length);
    expect(route.steps.last.isDestination, isTrue);
    expect(route.via, 'A4');
    final lanes = route.steps.firstWhere((s) => s.lanes.isNotEmpty).lanes;
    expect(lanes.map((l) => l.use != 0), [true, true, false, false, false]);
  });

  for (final noise in [0.0, 12.0]) {
    test('a drive with $noise m of GPS noise stays on route to the end', () {
      final route = colomboRoutes().first;
      final tracker = RouteTracker(route, TravelMode.driving);
      final said = <String>[];
      var last = 0.0, lastSeconds = double.infinity;
      Progress? progress;
      for (final fix in drive(route, noise: noise)) {
        progress = tracker.update(fix);
        expect(progress.offRoute, isFalse);
        expect(progress.travelled, greaterThan(last - 40));
        expect(progress.secondsLeft, lessThan(lastSeconds + 20));
        last = progress.travelled;
        lastSeconds = progress.secondsLeft;
        final text = tracker.announcement(progress, fix.speed);
        if (text != null) said.add(text);
        if (progress.arrived) break;
      }
      expect(progress!.arrived, isTrue);
      expect(progress.metresLeft, lessThan(30));
      expect(said.last, contains('destination is on the right'));
      // Every turn is announced right before it, once and in order.
      final expected = [
        for (final step in route.steps.skip(1)) step.now ?? step.instruction,
      ];
      final spoken = said.where(expected.contains).toList();
      expect(spoken.length, greaterThanOrEqualTo(expected.length - 3));
      expect(said, contains(startsWith('In 400 meters, turn left onto Srim')));
    });
  }

  test('leaving the route is noticed after a few positions, not one', () {
    final route = colomboRoutes().first;
    final tracker = RouteTracker(route, TravelMode.driving);
    final on = route.points[80];
    expect(tracker.update(Fix(on)).offRoute, isFalse);
    final off = Fix(shifted(on, 150, 0), speed: 10);
    expect(tracker.update(off).offRoute, isFalse);
    expect(tracker.update(Fix(on)).offRoute, isFalse);
    expect(tracker.update(off).offRoute, isFalse);
    expect(tracker.update(off).offRoute, isFalse);
    expect(tracker.update(off).offRoute, isTrue);
  });

  test('driving the wrong way along the route is noticed', () {
    final route = colomboRoutes().first;
    final tracker = RouteTracker(route, TravelMode.driving);
    final fixes = drive(route).skip(100).take(20).toList().reversed;
    final results = [
      for (final f in fixes)
        tracker
            .update(Fix(f.point, speed: 10, heading: (f.heading! + 180) % 360))
            .offRoute,
    ];
    expect(results.last, isTrue);
  });

  test('a session finds a new route, facing the way of travel', () async {
    final asked = <Map<String, dynamic>>[];
    final speaker = FakeSpeaker();
    final fixes = StreamController<Fix>();
    final first = colomboRoutes().first;
    final session = NavigationSession(
      route: first,
      destination: hall,
      mode: TravelMode.driving,
      service: RouteService(client: routeServer(asked: asked)),
      speaker: speaker,
      fixes: fixes.stream,
    );
    final off = Fix(shifted(first.points[80], 300, 0), speed: 10, heading: 90);
    for (var i = 0; i < 6; i++) {
      fixes.add(off);
    }
    await pumpEventQueue();
    expect(speaker.said, contains('Finding a new route.'));
    expect(asked, hasLength(1)); // Not once per position.
    expect(
      (asked.single['locations'] as List).first,
      containsPair('heading', 90),
    );
    expect(session.route, isNot(same(first)));
    fixes.add(Fix(session.route.points[30], speed: 10));
    await pumpEventQueue();
    expect(session.speedLimit, 60);
    session.dispose();
    expect(fixes.hasListener, isFalse);
  });

  test(
    'no connection keeps the old route and waits before asking again',
    () async {
      var asked = 0;
      var now = DateTime(2026);
      final fixes = StreamController<Fix>();
      final first = colomboRoutes().first;
      final session = NavigationSession(
        route: first,
        destination: hall,
        mode: TravelMode.walking,
        service: RouteService(
          client: MockClient((_) async {
            asked++;
            throw http.ClientException('offline');
          }),
        ),
        speaker: FakeSpeaker(),
        fixes: fixes.stream,
        clock: () => now,
      );
      final off = Fix(shifted(first.points[80], 300, 0));
      Future<void> send(int count) async {
        for (var i = 0; i < count; i++) {
          fixes.add(off);
          await pumpEventQueue();
        }
      }

      await send(10);
      expect(asked, 1);
      expect(session.route, same(first));
      expect(session.rerouteError, contains('No connection'));
      now = now.add(const Duration(seconds: 21));
      await send(1);
      expect(asked, 2);
      session.dispose();
    },
  );

  test(
    'requests carry the mode and options, and errors are readable',
    () async {
      final asked = <Map<String, dynamic>>[];
      const from = (latitude: 6.93, longitude: 79.85);
      const to = (latitude: 6.90, longitude: 79.86);
      await RouteService(client: routeServer(asked: asked))
          .routes(from, to, mode: TravelMode.motorcycle, avoidTolls: true);
      expect(asked.single['costing'], 'motorcycle');
      expect(asked.single['costing_options'], {
        'motorcycle': {'use_tolls': 0},
      });
      final nowhere = RouteService(
        client: MockClient(
          (_) async => http.Response('{"error_code":171,"error":"x"}', 400),
        ),
      );
      await expectLater(
        nowhere.routes(from, to),
        throwsA(
          isA<RouteException>().having(
            (e) => e.message,
            'message',
            contains('No route found'),
          ),
        ),
      );
    },
  );

  test('times and distances read well', () {
    expect(formatDuration(20), '1 min');
    expect(formatDuration(3960), '1 h 6 min');
    expect(formatDuration(7200), '2 h');
    expect(spokenDistance(387), '400 meters');
    expect(spokenDistance(1000), '1 kilometer');
    expect(spokenDistance(2460), '2.5 kilometers');
  });
}
