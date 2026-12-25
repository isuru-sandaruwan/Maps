import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maps/main.dart';
import 'package:maps/color_theme.dart';
import 'package:maps/services/route_tracker.dart';
import 'package:maps/ui/vehicle_marker.dart';
import 'package:maps/vehicle_icon.dart';
import 'package:maps/services/library.dart';
import 'package:maps/services/place_service.dart';
import 'package:maps/services/navigation_session.dart';
import 'package:maps/ui/trip_progress_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  late Library library;
  late FakeSpeaker speaker;
  late StreamController<Fix> fixes;
  late FakeLocation location;

  Future<void> open(
    WidgetTester tester, {
    int status = 200,
    String key = 'pk.test.key',
    Stream<Fix> Function()? positions,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'mapboxKey': key});
    library = Library(await SharedPreferences.getInstance());
    final client = MockClient((request) async {
      if (status != 200) return http.Response('', status);
      final fort = {'amenity': 'cafe', 'name': 'Fort Cafe', 'phone': '011 2'};
      return http.Response(
        jsonEncode(
          request.url.path.contains('interpreter')
              ? {
                  'elements': [
                    {
                      'type': 'node',
                      'id': 5,
                      'lat': 6.93,
                      'lon': 79.85,
                      'tags': fort,
                    },
                  ],
                }
              : {
                  'features': [
                    {
                      'geometry': {
                        'coordinates': [79.85, 6.93],
                      },
                      'properties': {
                        'name': 'Fort Cafe',
                        'city': 'Colombo',
                        'osm_type': 'N',
                        'osm_id': 5,
                      },
                    },
                  ],
                },
        ),
        200,
      );
    });
    speaker = FakeSpeaker();
    fixes = StreamController();
    GeolocatorPlatform.instance = location = FakeLocation();
    await tester.pumpWidget(
      MapsApp(
        routes: FakeRoutes(),
        fixes: positions ?? () => fixes.stream,
        speaker: speaker,
        library: library,
        places: PlaceService(client: client),
        showMap: false,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String from) async {
    await tester.ensureVisible(find.text(from));
    await tester.pumpAndSettle();
    await tester.tap(find.text(from));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'fort');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fort Cafe').last);
    await tester.pumpAndSettle();
  }

  testWidgets('search, open a place, save it and find it under Me', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Where to?'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'fort');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fort Cafe'));
    await tester.pumpAndSettle();
    expect(find.text('Call'), findsOneWidget); // Details were looked up.

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Saved'), findsOneWidget);
    await tester.tap(find.text('Me'));
    await tester.pumpAndSettle();
    expect(find.text('Fort Cafe'), findsOneWidget);
  });

  testWidgets('a category lists places, and Back returns to the start', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Cafes'));
    await tester.pumpAndSettle();
    expect(find.text('Fort Cafe'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Where to?'), findsOneWidget);
  });

  testWidgets('switches to satellite images, also during a trip', (
    tester,
  ) async {
    await open(tester);
    Future<void> pick(String type) async {
      await tester.tap(find.byTooltip('Map layers'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(type));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20)); // Closes the sheet.
      await tester.pumpAndSettle();
    }

    expect(find.textContaining('Maxar'), findsNothing);
    await pick('Satellite');
    expect(find.textContaining('Maxar'), findsOneWidget);

    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await choose(tester, 'Choose where to go');
    await tester.ensureVisible(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Maxar'), findsOneWidget);
    await pick('Map');
    expect(find.textContaining('Maxar'), findsNothing);
    expect(find.byTooltip('End navigation'), findsOneWidget);
  });

  testWidgets('has three views, and a tap on the icon changes it', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await choose(tester, 'Choose where to go');
    await tester.ensureVisible(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    VehicleIcon shown() =>
        tester.widget<VehicleMarker>(find.byType(VehicleMarker)).icon;

    // As before: tilted, with the arrow and without the road's name.
    expect(shown(), VehicleIcon.arrow);
    expect(find.byType(RoadPill), findsNothing);
    await tester.tap(find.byTooltip('Switch to 3D+'));
    await tester.pumpAndSettle();
    expect(shown(), VehicleIcon.car);
    fixes.add(Fix(colomboRoutes()[0].pointAt(200), speed: 10));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(RoadPill, 'Olcott Mawatha'), findsOneWidget);
    await tester.tap(find.byTooltip('Switch to 2D'));
    await tester.pumpAndSettle();
    expect(shown(), VehicleIcon.arrow);

    await tester.tap(find.byTooltip('Change this icon'));
    await tester.pumpAndSettle();
    // Nothing changes until Done.
    await tester.tap(find.text('Bikes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(shown(), VehicleIcon.arrow);

    await tester.tap(find.byTooltip('Change this icon'));
    await tester.pumpAndSettle();
    expect(find.text('The arrow is always blue'), findsOneWidget);
    await tester.tap(find.text('Bikes'));
    await tester.pumpAndSettle();
    expect(find.text('Motorbike'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(find.text('Scooter'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Motorbike'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Red'));
    await tester.tap(find.byTooltip('Red'));
    await tester.pumpAndSettle();
    expect(find.text('Red'), findsOneWidget);
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(shown(), VehicleIcon.motorbike); // Now in every view.
    expect(
      tester.widget<VehicleMarker>(find.byType(VehicleMarker)).color,
      VehicleColor.red,
    );
    await tester.tap(find.byTooltip('Switch to 3D'));
    await tester.pumpAndSettle();
    expect(shown(), VehicleIcon.motorbike);
  });

  testWidgets('a colour theme changes the panels at once', (tester) async {
    await open(tester);
    Color primary() =>
        Theme.of(tester.element(find.text('Where to?'))).colorScheme.primary;
    final before = primary();
    await tester.tap(find.byTooltip('Map layers'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sunset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sunset'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(primary(), isNot(before));
    expect(primary(), Color(ColorTheme.sunset.day.accent));
  });

  testWidgets('a busy server shows a message and a retry', (tester) async {
    await open(tester, status: 504);
    await tester.tap(find.text('Fuel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('busy'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('a trip gets the fast positions, and the map the slow ones', (
    tester,
  ) async {
    await open(tester, positions: phoneFixes);
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await choose(tester, 'Choose where to go');
    expect(location.inUse!.distanceFilter, 25);

    await tester.ensureVisible(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(location.inUse, isA<AndroidSettings>());
    expect(location.inUse!.distanceFilter, 0);

    await tester.tap(find.byTooltip('End navigation'));
    await tester.pumpAndSettle();
    expect(location.inUse!.distanceFilter, 25);
  });

  testWidgets('plans a trip with stops, and changes them on the way', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await choose(tester, 'Choose where to go');
    await choose(tester, 'Add stop');
    await choose(tester, 'Add stop');
    expect(find.text('Fort Cafe'), findsNWidgets(3));
    await tester.ensureVisible(find.byTooltip('Remove Fort Cafe').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Fort Cafe').first);
    await tester.pumpAndSettle();
    expect(find.text('Fort Cafe'), findsNWidgets(2));

    await tester.ensureVisible(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Next stop: Fort Cafe'), findsOneWidget);
    await tester.tap(find.byTooltip('Stops'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Leave out this stop'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Next stop'), findsNothing);
  });

  testWidgets('navigates to a chosen place inside the app', (tester) async {
    await open(tester);
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await choose(tester, 'Choose where to go');
    expect(find.text('14 min'), findsOneWidget); // The best route's time.
    expect(find.textContaining('usually 10 min'), findsOneWidget);
    expect(find.text('Times include the traffic now.'), findsOneWidget);

    await tester.ensureVisible(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(speaker.said.first, startsWith('Drive west'));

    final route = colomboRoutes().first;
    fixes.add(Fix(route.points[30], speed: 10));
    await tester.pumpAndSettle();
    expect(find.text('36'), findsOneWidget); // km/h
    expect(find.text('60'), findsOneWidget); // The limit there.
    expect(find.byType(TripProgressBar), findsOneWidget);
    expect(find.text('TOLL'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('End'));
    await tester.pumpAndSettle();
    expect(find.text('Explore'), findsOneWidget);
    expect(fixes.hasListener, isFalse);
  });

  testWidgets('asks for a public Mapbox key first', (tester) async {
    await open(tester, key: '');
    Future<void> enter(String key) async {
      await tester.enterText(find.byType(TextField), key);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    await enter('sk.abc.def');
    expect(find.textContaining('secret key'), findsOneWidget);
    await enter('hello');
    expect(find.textContaining('starts with pk. and'), findsOneWidget);
    await enter(' pk.abc.d-f_1 ');
    expect(find.text('Where to?'), findsOneWidget);
    expect(library.mapboxKey, 'pk.abc.d-f_1');
  });
}
