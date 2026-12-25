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

  static const userAgent = 'MapsAndroidApp/0.7';

  /// The box that search stays inside, as west, south, east, north. It holds
  /// all of Sri Lanka and no land of any other country: India's nearest point,
  /// Dhanushkodi, is at 79.45 east, and Point Calimere is at 10.28 north.
  static const searchArea = (west: 79.5, south: 5.85, east: 81.95, north: 9.9);
  static const searchCountry = 'LK';

  /// Where the map opens before the phone's location is known: Colombo.
  static const startLatitude = 6.9271;
  static const startLongitude = 79.8612;
}
