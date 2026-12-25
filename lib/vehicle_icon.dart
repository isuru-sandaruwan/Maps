import 'models/trip_route.dart';

/// What stands for the person on the map during a trip.
enum VehicleIcon {
  car('Car', tilted: 104, flat: 84, lift: 0.07),
  motorbike('Motorbike', tilted: 82, flat: 92, lift: 0.19),
  bicycle('Bicycle', tilted: 82, flat: 100, lift: 0.19),
  walker('Walker', tilted: 82, flat: 130, lift: 0.19),
  arrow('Arrow', tilted: arrowSize, flat: arrowSize, lift: 0);

  const VehicleIcon(
    this.label, {
    required this.tilted,
    required this.flat,
    required this.lift,
  });

  static const arrowSize = 60.0;

  final String label;

  /// Width and height of the picture on a tilted and on a flat map. A good
  /// half of it is the glow, so that every icon looks as big as the arrow.
  final double tilted, flat;

  double size({required bool fromBehind}) => fromBehind ? tilted : flat;

  /// How far the point where it touches the road is below the middle of the
  /// picture taken from behind, as a share of its height.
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
