import 'package:flutter_test/flutter_test.dart';
import 'package:maps/models/place.dart';
import 'package:maps/services/google_maps.dart';

void main() {
  const fort = Place(
    name: 'Fort & Sons',
    latitude: 6.93,
    longitude: 79.85,
    address: 'Colombo',
  );

  test('links carry the place, mode and options', () {
    final trip = GoogleMapsLink.navigate(
      fort,
      mode: TravelMode.motorcycle,
      avoidTolls: true,
      avoidHighways: true,
    );
    expect(trip.path, '/maps/dir/');
    expect(trip.queryParameters, {
      'api': '1',
      'destination': '6.930000,79.850000',
      'travelmode': 'two-wheeler',
      'dir_action': 'navigate',
      'avoid': 'tolls,highways',
    });
    expect(
      GoogleMapsLink.reviews(fort).queryParameters['query'],
      'Fort & Sons, Colombo',
    );
    final traffic = GoogleMapsLink.traffic(6.93, 79.85, 13.4);
    expect(traffic.path, '/maps/@');
    expect(traffic.queryParameters, containsPair('layer', 'traffic'));
    expect(traffic.queryParameters, containsPair('zoom', '13'));
    expect(
      GoogleMapsLink.streetView(fort).queryParameters,
      containsPair('map_action', 'pano'),
    );
  });
}
