import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart'
    show MapboxOptions;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/library.dart';
import 'services/navigation_session.dart';
import 'services/place_service.dart';
import 'services/route_service.dart';
import 'services/route_tracker.dart';
import 'ui/home_screen.dart';
import 'ui/mapbox_key_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final library = Library(await SharedPreferences.getInstance());
  // Mapbox's map stops the app when it is made without a key.
  void useKey() {
    if (library.mapboxKey.isNotEmpty) {
      MapboxOptions.setAccessToken(library.mapboxKey);
    }
  }

  useKey();
  library.addListener(useKey);
  runApp(
    MapsApp(
      library: library,
      places: PlaceService(),
      routes: MapboxRouteService(),
    ),
  );
}

class MapsApp extends StatelessWidget {
  const MapsApp({
    super.key,
    required this.library,
    required this.places,
    required this.routes,
    this.fixes = phoneFixes,
    this.speaker,
    this.showMap = true,
  });

  final Library library;
  final PlaceService places;
  final RouteService routes;

  /// Positions during a trip, and the voice. Tests replace them.
  final Stream<Fix> Function() fixes;
  final Speaker? speaker;

  /// False in widget tests, where the native map can't run.
  final bool showMap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) => MaterialApp(
      title: 'Maps',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, library.colorTheme),
      darkTheme: buildTheme(Brightness.dark, library.colorTheme),
      themeMode: library.themeMode,
      home: library.mapboxKey.isEmpty
          ? MapboxKeyPage(library: library)
          : HomeScreen(
              library: library,
              places: places,
              routes: routes,
              fixes: fixes,
              speaker: speaker,
              showMap: showMap,
            ),
    ),
  );
}
