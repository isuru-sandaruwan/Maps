import 'models/trip_route.dart';

/// What stands for the person on the map during a trip.
enum VehicleIcon {
  car('Car', size: 180, lift: 0.07),
  motorbike('Motorbike', size: 150, lift: 0.19),
  bicycle('Bicycle', size: 150, lift: 0.19),
  walker('Walker', size: 150, lift: 0.19),
  arrow('Arrow', size: 60, lift: 0);

  const VehicleIcon(this.label, {required this.size, required this.lift});

  final String label;

  /// Width and height on the screen, with the glow around it.
  final double size;

  /// How far the point where it touches the road is below the middle of the
  /// picture taken from behind, as a share of [size].
  final double lift;

  bool get isPicture => this != arrow;

  /// Pictures of small 3D models: seen from behind and a little above, like
  /// the tilted map, or from straight above, like the flat map.
  String picture({required bool fromBehind}) =>
      'assets/vehicles/${name}_${fromBehind ? 'behind' : 'above'}.png';

  static VehicleIcon usualFor(TravelMode mode) => switch (mode) {
    TravelMode.driving => car,
    TravelMode.motorcycle => motorbike,
    TravelMode.cycling => bicycle,
    TravelMode.walking => walker,
  };
}
