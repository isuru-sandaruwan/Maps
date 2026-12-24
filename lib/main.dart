import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services/library.dart';
import 'services/place_service.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final library = Library(await SharedPreferences.getInstance());
  runApp(MapsApp(library: library, places: PlaceService()));
}

class MapsApp extends StatelessWidget {
  const MapsApp({
    super.key,
    required this.library,
    required this.places,
    this.showMap = true,
  });

  final Library library;
  final PlaceService places;

  /// False in widget tests, where the native map can't run.
  final bool showMap;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) => MaterialApp(
      title: 'Maps',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: library.themeMode,
      home: HomeScreen(library: library, places: places, showMap: showMap),
    ),
  );
}
