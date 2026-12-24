import '../models/place.dart';

/// Links that open the official Google Maps app, or its website when the app
/// isn't installed. They are free and need no key:
/// https://developers.google.com/maps/documentation/urls/get-started
///
/// Live traffic, bus times, reviews and Street View come from here. Google's
/// terms don't allow an app like this one to show that data itself.
abstract final class GoogleMapsLink {
  static String _at(double lat, double lon) =>
      '${lat.toStringAsFixed(6)},${lon.toStringAsFixed(6)}';

  static Uri _link(String path, Map<String, String> query) =>
      Uri.https('www.google.com', '/maps/$path', {'api': '1', ...query});

  /// Bus and train times, which the map's own route server doesn't have.
  static Uri transit(Place to) => _link('dir/', {
    'destination': _at(to.latitude, to.longitude),
    'travelmode': 'transit',
  });

  static Uri traffic(double lat, double lon, double zoom) => _link('@', {
    'map_action': 'map',
    'center': _at(lat, lon),
    'zoom': '${zoom.round().clamp(3, 20)}',
    'layer': 'traffic',
  });

  static Uri streetView(Place place) => _link('@', {
    'map_action': 'pano',
    'viewpoint': _at(place.latitude, place.longitude),
  });

  /// Searches for the place, to see its reviews, photos and busy times.
  static Uri reviews(Place place) => _link('search/', {
    'query': [
      place.name,
      if (place.address.isNotEmpty)
        place.address
      else
        _at(place.latitude, place.longitude),
    ].join(', '),
  });
}
