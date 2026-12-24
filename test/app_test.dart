import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:maps/main.dart';
import 'package:maps/services/library.dart';
import 'package:maps/services/place_service.dart';
import 'package:maps/services/route_service.dart';
import 'package:maps/services/route_tracker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

void main() {
  late Library library;
  late FakeSpeaker speaker;
  late StreamController<Fix> fixes;

  Future<void> open(WidgetTester tester, {int status = 200}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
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
    GeolocatorPlatform.instance = FakeLocation();
    await tester.pumpWidget(
      MapsApp(
        routes: RouteService(client: routeServer()),
        fixes: () => fixes.stream,
        speaker: speaker,
        library: library,
        places: PlaceService(client: client),
        showMap: false,
      ),
    );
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

  testWidgets('a busy server shows a message and a retry', (tester) async {
    await open(tester, status: 504);
    await tester.tap(find.text('Fuel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('busy'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('navigates to a chosen place inside the app', (tester) async {
    await open(tester);
    await tester.tap(find.text('Routes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose where to go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'fort');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fort Cafe'));
    await tester.pumpAndSettle();
    expect(find.text('14 min'), findsOneWidget); // The best route's time.

    await tester.ensureVisible(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(speaker.said.first, startsWith('Drive west.'));

    final route = colomboRoutes().first;
    fixes.add(Fix(route.points[30], speed: 10));
    await tester.pumpAndSettle();
    expect(find.text('36'), findsOneWidget); // km/h
    expect(find.text('60'), findsOneWidget); // The limit there.

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('End'));
    await tester.pumpAndSettle();
    expect(find.text('Explore'), findsOneWidget);
    expect(fixes.hasListener, isFalse);
  });
}
