import 'models/trip_route.dart';

enum VehicleKind {
  car('Cars'),
  bike('Bikes'),
  other('More');

  const VehicleKind(this.label);

  final String label;

  List<VehicleIcon> get icons => [
    for (final icon in VehicleIcon.values)
      if (icon.kind == this) icon,
  ];
}

/// The side a picture of a vehicle was taken from.
enum VehicleSide { front, behind, above }

/// What stands for the person on the map during a trip.
enum VehicleIcon {
  car('Sedan', VehicleKind.car),
  suv('SUV', VehicleKind.car),
  pickup('Pickup', VehicleKind.car),
  sports('Sports car', VehicleKind.car),
  mini('Small car', VehicleKind.car),
  motorbike('Motorbike', VehicleKind.bike),
  scooter('Scooter', VehicleKind.bike),
  sportbike('Sports bike', VehicleKind.bike),
  ebike('Electric bike', VehicleKind.bike),
  bicycle('Bicycle', VehicleKind.other),
  walker('Walker', VehicleKind.other),
  arrow('Arrow', VehicleKind.other);

  const VehicleIcon(this.label, this.kind);

  final String label;
  final VehicleKind kind;

  /// Width and height on the screen. About half of a picture is the glow, so
  /// that every icon looks as big as the arrow.
  double get size => isPicture ? 104 : 60;

  /// How far the point where it touches the road is below the middle of the
  /// picture taken from behind, as a share of its height.
  static const lift = 0.16;

  bool get isPicture => this != arrow;

  /// Pictures of small 3D models: seen from behind and a little above, like
  /// the tilted map, from straight above, like the flat map, or from the front
  /// for choosing one.
  String picture(VehicleSide side, VehicleColor color) =>
      'assets/vehicles/${name}_${side.name}_${color.name}.webp';

  static VehicleIcon usualFor(TravelMode mode) => switch (mode) {
    TravelMode.driving => car,
    TravelMode.motorcycle => motorbike,
    TravelMode.cycling => bicycle,
    TravelMode.walking => walker,
  };
}

/// Colours the vehicles come in. [argb] is for the button that picks it.
enum VehicleColor {
  white('White', 0xFFF3F5F8),
  black('Black', 0xFF17191D),
  grey('Grey', 0xFF74899A),
  red('Red', 0xFFEA3340),
  blue('Sky blue', 0xFF1E90FF),
  yellow('Yellow', 0xFFFFC800),
  teal('Teal', 0xFF0C8291),
  purple('Purple', 0xFFAB3FB6);

  const VehicleColor(this.label, this.argb);

  final String label;
  final int argb;
}
