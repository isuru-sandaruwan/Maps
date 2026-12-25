/// How the map looks during a trip.
enum TripView {
  flat('2D'),
  tilted('3D'),

  /// Lower and closer, with road markings, bridges, traffic lights, the road's
  /// name and an arrow drawn on the next turn.
  detailed('3D+');

  const TripView(this.label);

  final String label;

  TripView get next => values[(index + 1) % values.length];
}
