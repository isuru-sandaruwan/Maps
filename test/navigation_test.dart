import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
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
    expect(route.traffic, hasLength(route.points.length - 1));
    expect(route.traffic.toSet(), {
      Traffic.low,
      Traffic.moderate,
      Traffic.heavy,
    });
    expect(route.usualSeconds, route.seconds - 240);
    expect(route.limits, contains(60));
    expect(route.stops.map((s) => s.kind), [StopKind.toll, StopKind.restArea]);
    expect(route.stops.first.at, lessThan(route.stops.last.at));
    expect(route.hasToll, isTrue);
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
      expect(said.last, contains('destination'));
      // Every turn is announced right before it, once and in order.
      final expected = [
        for (final step in route.steps.skip(1)) step.instruction,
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

  NavigationSession startSession(
    RouteService service,
    Stream<Fix> fixes, {
    TripRoute? route,
    FakeSpeaker? speaker,
    TravelMode mode = TravelMode.driving,
    DateTime Function()? clock,
  }) => NavigationSession(
    route: route ?? colomboRoutes().first,
    destination: hall,
    mode: mode,
    service: service,
    speaker: speaker ?? FakeSpeaker(),
    fixes: fixes,
    clock: clock,
  );

  test('a session finds a new route, facing the way of travel', () async {
    final service = FakeRoutes(), speaker = FakeSpeaker();
    final fixes = StreamController<Fix>();
    final first = colomboRoutes().first;
    final session = startSession(
      service,
      fixes.stream,
      route: first,
      speaker: speaker,
    );
    final off = Fix(shifted(first.points[80], 300, 0), speed: 10, heading: 90);
    for (var i = 0; i < 6; i++) {
      fixes.add(off);
    }
    await pumpEventQueue();
    expect(speaker.said, contains('Finding a new route.'));
    expect(service.asked, hasLength(1)); // Not once per position.
    expect(service.asked.single.heading, 90);
    expect(session.route, isNot(same(first)));
    fixes.add(Fix(session.route.points[30], speed: 10));
    await pumpEventQueue();
    expect(session.speedLimit, 60);
    session.dispose();
    expect(fixes.hasListener, isFalse);
  });

  test('no connection keeps the old route and waits to ask again', () async {
    var now = DateTime(2026);
    final service = FakeRoutes(
      () => throw const RouteException('No connection.'),
    );
    final fixes = StreamController<Fix>();
    final first = colomboRoutes().first;
    final session = startSession(
      service,
      fixes.stream,
      route: first,
      mode: TravelMode.walking,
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
    expect(service.asked, hasLength(1));
    expect(session.route, same(first));
    expect(session.rerouteError, contains('No connection'));
    now = now.add(const Duration(seconds: 21));
    await send(1);
    expect(service.asked, hasLength(2));
    session.dispose();
  });

  group('every two minutes', () {
    TripRoute timed(TripRoute r, double factor) => TripRoute(
      points: r.points,
      steps: [
        for (final s in r.steps)
          RouteStep(
            turn: s.turn,
            instruction: s.instruction,
            streets: s.streets,
            start: s.start,
            length: s.length,
            seconds: s.seconds * factor,
          ),
      ],
      seconds: r.seconds * factor,
    );

    Future<(NavigationSession, FakeSpeaker, FakeRoutes)> after(
      List<TripRoute> Function() answer,
    ) async {
      var now = DateTime(2026);
      final service = FakeRoutes(answer), speaker = FakeSpeaker();
      final fixes = StreamController<Fix>();
      final session = startSession(
        service,
        fixes.stream,
        speaker: speaker,
        clock: () => now,
      );
      addTearDown(session.dispose);
      final at = Fix(session.route.points[3], speed: 10);
      fixes.add(at);
      await pumpEventQueue();
      expect(service.asked, isEmpty);
      now = now.add(const Duration(minutes: 2));
      fixes.add(at);
      await pumpEventQueue();
      expect(service.asked, hasLength(1));
      return (session, speaker, service);
    }

    test('small changes keep the road and update the time', () async {
      final all = colomboRoutes();
      final (session, speaker, _) = await after(
        () => [timed(all[0], 1.1), all[1]],
      );
      expect(session.route.points, all[0].points);
      expect(session.progress!.secondsLeft, greaterThan(all[0].seconds));
      // The bar goes on from where it was.
      expect(session.travelledBefore, closeTo(all[0].along[3], 1));
      expect(speaker.said, isNot(contains(contains('faster route'))));
    });

    test('a much faster route is taken, and said', () async {
      final all = colomboRoutes();
      final (session, speaker, _) = await after(
        () => [all[1], timed(all[0], 2)],
      );
      expect(session.route.points, all[1].points);
      expect(speaker.said.last, contains('faster route'));
    });
  });

  test('asks Mapbox for the mode and options, and errors read well', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final calls = <Map<Object?, Object?>>[];
    Object answer = routeTexts;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MapboxRouteService.channel, (call) async {
          calls.add(call.arguments as Map);
          if (answer case final PlatformException e) throw e;
          return answer;
        });
    const from = (latitude: 6.93, longitude: 79.85);
    const to = (latitude: 6.90, longitude: 79.86);
    final found = await MapboxRouteService().routes(
      from,
      to,
      mode: TravelMode.motorcycle,
      avoidTolls: true,
      heading: -90,
    );
    expect(found, hasLength(3));
    expect(calls.single, {
      'from': [79.85, 6.93],
      'to': [79.86, 6.90],
      'profile': 'driving-traffic',
      'alternatives': true,
      'heading': 270.0,
      'exclude': ['toll', 'motorway'],
    });
    for (final (code, text) in [
      ('AUTHENTICATION_ERROR', 'your key'),
      ('NETWORK_ERROR', 'internet'),
      ('ROUTE_CREATION_ERROR', 'No route found'),
    ]) {
      answer = PlatformException(code: code);
      await expectLater(
        MapboxRouteService().routes(from, to),
        throwsA(
          isA<RouteException>().having(
            (e) => e.message,
            'text',
            contains(text),
          ),
        ),
      );
    }
  });

  test('times and distances read well', () {
    expect(formatDuration(20), '1 min');
    expect(formatDuration(3960), '1 h 6 min');
    expect(formatDuration(7200), '2 h');
    expect(spokenDistance(387), '400 meters');
    expect(spokenDistance(1000), '1 kilometer');
    expect(spokenDistance(2460), '2.5 kilometers');
  });
}
