/// Addresses of the online services the app talks to.
///
/// These are free public servers with fair-use limits. They are fine for
/// development and a small group of testers. Before a public release, point
/// them at our own servers with `--dart-define`, for example
/// `flutter build apk --dart-define=SEARCH_URL=https://search.example.com`.
abstract final class Config {
  static const tilesUrl = String.fromEnvironment(
    'TILES_URL',
    defaultValue: 'https://tiles.openfreemap.org/planet',
  );
  static const glyphsUrl = String.fromEnvironment(
    'GLYPHS_URL',
    defaultValue: 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
  );

  /// A Photon server: search as you type, and addresses for map points.
  static const searchUrl = String.fromEnvironment(
    'SEARCH_URL',
    defaultValue: 'https://photon.komoot.io',
  );

  /// An Overpass server: nearby places, and details such as opening hours.
  static const overpassUrl = String.fromEnvironment(
    'OVERPASS_URL',
    defaultValue: 'https://overpass-api.de/api/interpreter',
  );

  /// A Valhalla server: routes, turn instructions and speed limits.
  static const routeUrl = String.fromEnvironment(
    'ROUTE_URL',
    defaultValue: 'https://valhalla1.openstreetmap.de',
  );

  static const userAgent = 'MapsAndroidApp/0.3';

  /// Where the map opens before the phone's location is known: Colombo.
  static const startLatitude = 6.9271;
  static const startLongitude = 79.8612;
}
