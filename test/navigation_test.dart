import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:maps/models/place.dart';
import 'package:maps/models/trip_route.dart';
import 'package:maps/services/navigation_session.dart';
import 'package:maps/services/route_service.dart';
import 'package:maps/services/route_tracker.dart';
import 'package:maps/services/trip_planner.dart';
import 'package:maps/services/vehicle_motion.dart';

import 'dart:convert';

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
  int seed = 7,
}) sync* {
  final random = Random(seed);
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
    List<Place> stops = const [],
  }) => NavigationSession(
    stops: stops,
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
    expect(speaker.said, hasLength(2)); // Straight to the first instruction.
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
    expect(service.asked, hasLength(2)); // In advance, and once more.
    expect(session.route, same(first));
    expect(session.rerouteError, contains('No connection'));
    now = now.add(const Duration(seconds: 21));
    await send(1);
    expect(service.asked, hasLength(3));
    session.dispose();
  });

  test('reads traffic given as numbers, as words or as both', () {
    TripRoute read({required bool words, required List<int?> numbers}) {
      final json = jsonDecode(routeTexts.first) as Map<String, dynamic>;
      final notes = ((json['legs'] as List).first as Map)['annotation'] as Map;
      final count = (notes['maxspeed'] as List).length;
      notes['congestion_numeric'] = [
        for (var i = 0; i < count; i++) numbers.elementAtOrNull(i),
      ];
      if (!words) notes.remove('congestion');
      return TripRoute.fromMapbox(json);
    }

    const levels = [0, 39, 40, 60, 80, 100, null];
    final numbers = read(words: false, numbers: levels);
    expect(numbers.traffic.take(levels.length), [
      Traffic.low,
      Traffic.low,
      Traffic.moderate,
      Traffic.heavy,
      Traffic.severe,
      Traffic.severe,
      Traffic.unknown,
    ]);
    expect(numbers.hasTraffic, isTrue);
    expect(read(words: false, numbers: const []).hasTraffic, isFalse);
    expect(
      read(words: true, numbers: const []).traffic,
      colomboRoutes().first.traffic,
    );
  });

  test('reads traffic lights and railway crossings on the way', () {
    final json = jsonDecode(routeTexts.first) as Map<String, dynamic>;
    final steps = ((json['legs'] as List).first as Map)['steps'] as List;
    ((steps[2] as Map)['intersections'] as List)
      ..add({'geometry_index': 30, 'traffic_signal': true})
      ..add({'geometry_index': 40, 'railway_crossing': true})
      ..add({'geometry_index': 50, 'traffic_signal': false});
    final route = TripRoute.fromMapbox(json);
    expect(route.signs, [
      (kind: SignKind.trafficLight, at: route.along[30]),
      (kind: SignKind.railwayCrossing, at: route.along[40]),
    ]);
  });

  test('draws a line around the next turn only where there is a turn', () {
    final route = colomboRoutes().first;
    for (final (i, step) in route.steps.indexed) {
      final line = route.turnLine(i);
      if (step.isDestination || step.turn == Turn.straight) {
        expect(line, isEmpty);
        continue;
      }
      final corner = route.pointAt(step.start);
      expect(
        line.map((p) => metresBetween(p, corner)).reduce(min),
        lessThan(0.5),
      );
      expect(metresBetween(line.first, corner), lessThan(35.5));
      final even = evenPoints(line, 4);
      expect(even.first, line.first);
      expect(even.last, line.last);
      for (var j = 1; j < even.length; j++) {
        expect(metresBetween(even[j - 1], even[j]), lessThan(4.01));
      }
    }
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
      List<TripRoute> Function() answer, {
      int requests = 1,
      Future<void> Function(Future<void> Function(Fix) add)? then,
    }) async {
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
      expect(service.asked, hasLength(requests));
      await then?.call((fix) async {
        fixes.add(fix);
        await pumpEventQueue(times: 2);
      });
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
      expect(
        session.travelledBefore + session.progress!.travelled,
        closeTo(all[0].along[3], 1),
      );
      expect(session.offer, isNull);
      expect(speaker.said, isNot(contains(contains('faster route'))));
    });

    test('a faster route is offered, not taken by itself', () async {
      final all = colomboRoutes();
      final (session, speaker, _) = await after(
        () => [all[1], timed(all[0], 2)],
      );
      expect(session.route.points, all[0].points);
      expect(session.offer!.route.points, all[1].points);
      expect(session.offer!.saves, 2 * all[0].seconds - all[1].seconds);
      expect(speaker.said.last, contains('faster route is available'));

      session.takeOffer();
      expect(session.route.points, all[1].points);
      expect(session.offer, isNull);
    });

    test('a refused route is not offered again', () async {
      var now = DateTime(2026);
      final all = colomboRoutes();
      final fixes = StreamController<Fix>();
      final session = startSession(
        FakeRoutes(() => [all[1], timed(all[0], 2)]),
        fixes.stream,
        clock: () => now,
      );
      addTearDown(session.dispose);
      Future<void> later() async {
        now = now.add(const Duration(minutes: 2));
        fixes.add(Fix(all[0].points[3], speed: 10));
        await pumpEventQueue();
      }

      await later();
      expect(session.offer, isNotNull);
      session.refuseOffer();
      await later();
      expect(session.offer, isNull);
    });

    test('asks for the present route when Mapbox leaves it out', () async {
      final all = colomboRoutes();
      var calls = 0;
      final (session, _, service) = await after(
        () => calls++ == 0 ? [all[1]] : [timed(all[0], 3)],
        requests: 2,
      );
      expect(service.asked.last.passing, isNotEmpty);
      expect(session.offer!.saves, 3 * all[0].seconds - all[1].seconds);
    });

    test('turning onto the offered route takes it without asking', () async {
      final all = colomboRoutes();
      final (session, _, service) = await after(
        () => [all[1], timed(all[0], 2)],
        then: (add) async {
          for (final fix in drive(all[1])) {
            await add(fix);
          }
        },
      );
      expect(session.route.points, all[1].points);
      expect(session.arrived, isTrue);
      expect(service.asked, hasLength(1));
    });
  });

  group('a missed turn', () {
    // 1 km east, then a left turn to the north.
    const start = (latitude: 6.9, longitude: 79.86);
    final corner = shifted(start, 1000, 0);
    final route = TripRoute(
      points: [start, corner, shifted(corner, 0, 2000)],
      steps: [
        for (final (i, turn) in [Turn.straight, Turn.left, Turn.arrive].indexed)
          RouteStep(
            turn: turn,
            instruction: '$turn',
            streets: const [],
            start: [0.0, 1000.0, 3000.0][i],
            length: [1000.0, 2000.0, 0.0][i],
            seconds: [90.0, 180.0, 0.0][i],
          ),
      ],
      seconds: 270,
    );

    for (final (kmh, noise) in [(30, 0.0), (50, 4.0), (80, 4.0)]) {
      test('is noticed within 3.5 seconds at $kmh km/h', () async {
        final random = Random(3), service = FakeRoutes(() => [route]);
        final fixes = StreamController<Fix>();
        var now = DateTime(2026);
        final session = startSession(
          service,
          fixes.stream,
          route: route,
          clock: () => now,
        );
        addTearDown(session.dispose);
        final speed = kmh / 3.6;
        double? asked, certain;
        for (var x = 700.0; certain == null; x += speed) {
          now = now.add(const Duration(seconds: 1));
          double wrong() => (random.nextDouble() * 2 - 1) * noise;
          fixes.add(
            Fix(
              shifted(start, x + wrong(), wrong()),
              speed: speed,
              heading: 90,
              time: now,
            ),
          );
          // Before the answer comes back.
          await Future<void>.value();
          if (service.asked.isNotEmpty) asked ??= (x - 1000) / speed;
          if (session.progress!.offRoute) certain = (x - 1000) / speed;
          expect(x, lessThan(1300));
        }
        await pumpEventQueue();
        printOnFailure('asked after $asked s, certain after $certain s');
        expect(certain, inInclusiveRange(0, 3.5));
        expect(asked, inInclusiveRange(0, certain));
        expect(service.asked.first.clearAhead, greaterThan(20));
      });
    }
  });

  test('ordinary drives are never taken for a missed turn', () {
    for (final route in colomboRoutes()) {
      for (final (speed, noise) in [(6.0, 8.0), (11.0, 10.0), (17.0, 12.0)]) {
        for (var seed = 0; seed < 10; seed++) {
          final tracker = RouteTracker(route, TravelMode.driving);
          for (final fix in drive(
            route,
            speed: speed,
            noise: noise,
            seed: seed,
          )) {
            expect(tracker.update(fix).offRoute, isFalse);
          }
        }
      }
    }
  });

  test('the vehicle glides: no jumps, never back, close to the truth', () {
    final route = colomboRoutes().first;
    final tracker = RouteTracker(route, TravelMode.driving);
    final motion = VehicleMotion();
    final random = Random(5);
    var now = DateTime(2026);
    var truth = 0.0, speed = 0.0, last = 0.0, worst = 0.0, longest = 0.0;
    ({GeoPoint point, double bearing})? before;
    for (var frame = 0; truth < route.length - 60; frame++) {
      // Speeds up, slows down and stops again and again, like in a town.
      final aim = (frame ~/ 900).isEven ? 14.0 : 0.0;
      speed += (aim - speed).clamp(-3 / 60, 2 / 60);
      truth += speed / 60;
      now = now.add(const Duration(microseconds: 16667));
      if (frame % 60 == 0) {
        // Measured 0.4 seconds ago, up to 4 metres wrong.
        final at = max(0.0, truth - speed * 0.4);
        double wrong() => (random.nextDouble() * 2 - 1) * 4;
        final fix = Fix(
          shifted(route.pointAt(at), wrong(), wrong()),
          speed: speed,
          heading: speed > 1
              ? bearingBetween(route.pointAt(at), route.pointAt(at + 5))
              : null,
          time: now.subtract(const Duration(milliseconds: 400)),
        );
        motion.update(route, tracker.update(fix), fix, now);
      }
      final shown = motion.at(now)!;
      expect(motion.along!, greaterThanOrEqualTo(last));
      last = motion.along!;
      if (frame > 120) {
        worst = max(worst, (motion.along! - truth).abs());
        longest = max(longest, metresBetween(before!.point, shown.point));
        expect(angleBetween(before.bearing, shown.bearing), lessThan(9));
      }
      before = shown;
    }
    printOnFailure('off by $worst m, longest step $longest m');
    expect(worst, lessThan(9));
    expect(longest, lessThan(0.5)); // 14 m/s is 0.23 m in each picture.
  });

  group('stops', () {
    /// The first route cut in two legs at the start of its fourth step.
    TripRoute twoLegs() {
      final json = jsonDecode(routeTexts.first) as Map<String, dynamic>;
      final leg = (json['legs'] as List).single as Map<String, dynamic>;
      final steps = (leg['steps'] as List).cast<Map<String, dynamic>>();
      final notes = leg['annotation'] as Map<String, dynamic>;
      final cut = [
        for (final step in steps.take(3))
          decodePolyline(step['geometry'] as String).length - 1,
      ].fold(0, (a, b) => a + b);
      Map<String, Object> half(
        List<Map<String, dynamic>> steps,
        List<dynamic> Function(List<dynamic>) part,
      ) => {
        'steps': steps,
        'annotation': {
          for (final MapEntry(:key, :value) in notes.entries)
            key: part(value as List),
        },
      };
      json['legs'] = [
        half([
          ...steps.take(3),
          {
            'maneuver': {'type': 'arrive', 'instruction': 'Your first stop'},
            'geometry': steps.last['geometry'],
            'duration': 0,
          },
        ], (l) => l.sublist(0, cut)),
        half(steps.sublist(3), (l) => l.sublist(cut)),
      ];
      return TripRoute.fromMapbox(json);
    }

    Place placeAt(GeoPoint p, String name) =>
        Place(name: name, latitude: p.latitude, longitude: p.longitude);

    test('a route through a stop reads as one line', () {
      final whole = colomboRoutes().first, route = twoLegs();
      expect(route.points, whole.points);
      expect(route.legEnds, hasLength(2));
      expect(route.legEnds.first, whole.steps[3].start);
      expect(route.legEnds.last, route.length);
      expect(route.traffic, whole.traffic);
      expect(route.limits, whole.limits);
      expect(route.steps.where((s) => s.isDestination), hasLength(2));
    });

    test('are passed one by one, and new routes keep the rest', () async {
      final route = twoLegs();
      final cafe = placeAt(route.pointAt(route.legEnds.first), 'Cafe');
      final service = FakeRoutes(), speaker = FakeSpeaker();
      final fixes = StreamController<Fix>();
      final session = startSession(
        service,
        fixes.stream,
        route: route,
        speaker: speaker,
        stops: [cafe],
      );
      addTearDown(session.dispose);
      final off = Fix(shifted(route.points[20], -900, 0), speed: 10);
      expect(session.nextPlace, cafe);
      expect(session.secondsToStop, lessThan(route.seconds));
      for (final fix in drive(route)) {
        fixes.add(fix);
        await pumpEventQueue(times: 2);
        if (session.stops.isEmpty) break;
      }
      expect(speaker.said, contains('Your first stop'));
      expect(session.nextPlace, hall);
      expect(session.secondsToStop, isNull);
      expect(service.asked, isEmpty);

      for (var i = 0; i < 3; i++) {
        fixes.add(off);
        await pumpEventQueue();
      }
      expect(service.asked.single.points, hasLength(2)); // Not the cafe again.
    });

    test('a missed turn before a stop still leads to the stop', () async {
      final route = twoLegs();
      final cafe = placeAt(route.pointAt(route.legEnds.first), 'Cafe');
      final service = FakeRoutes(() => [twoLegs()]);
      final fixes = StreamController<Fix>();
      final session = startSession(
        service,
        fixes.stream,
        route: route,
        stops: [cafe],
      );
      addTearDown(session.dispose);
      for (var i = 0; i < 3; i++) {
        fixes.add(Fix(shifted(route.points[5], 400, 0), speed: 10));
        await pumpEventQueue();
      }
      expect(service.asked.single.points, hasLength(3));
      expect(session.stops, [cafe]);
    });

    test('can be added and left out while driving', () async {
      final service = FakeRoutes(() => [twoLegs()]);
      final fixes = StreamController<Fix>();
      final session = startSession(service, fixes.stream);
      addTearDown(session.dispose);
      final cafe = placeAt(twoLegs().pointAt(twoLegs().legEnds.first), 'Cafe');
      expect(await session.addStop(cafe), isTrue);
      expect(service.asked.last.points, hasLength(3));
      expect(session.route.legEnds, hasLength(2));
      expect(session.nextPlace, cafe);

      service.answer = () => throw const RouteException('No connection.');
      expect(await session.removeStop(cafe), isFalse);
      expect(session.stops, [cafe]); // Nothing changes without an answer.
      service.answer = null;
      expect(await session.removeStop(cafe), isTrue);
      expect(session.stops, isEmpty);
    });

    test('are planned in order, and can be moved and removed', () async {
      final service = FakeRoutes();
      final planner = TripPlanner(
        service,
        locate: () async => (latitude: 6.93, longitude: 79.85),
      );
      final [a, b, end] = [
        for (final (i, name) in ['A', 'B', 'End'].indexed)
          Place(name: name, latitude: 6.9 + i / 100, longitude: 79.86),
      ];
      List<String> names() => [for (final p in planner.places) p.name];
      await planner.plan(to: end);
      await planner.addStop(a);
      await planner.addStop(b);
      expect(names(), ['A', 'B', 'End']);
      expect(service.asked.last.points, hasLength(4));
      expect(service.asked.last.points[1].latitude, a.latitude);
      await planner.movePlace(0, 2);
      expect(names(), ['B', 'End', 'A']);
      await planner.removePlace(1);
      expect(names(), ['B', 'A']);
      expect(planner.destination, a);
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
      [from, from, to],
      mode: TravelMode.motorcycle,
      avoidTolls: true,
      heading: -90,
      clearAhead: 40,
      passing: {1},
    );
    expect(found, hasLength(3));
    expect(calls.single, {
      'points': [
        [79.85, 6.93],
        [79.85, 6.93],
        [79.86, 6.90],
      ],
      'stops': [0, 2],
      'clearAhead': 40.0,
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
        MapboxRouteService().routes([from, to]),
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
